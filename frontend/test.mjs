import { strict as assert } from 'node:assert'
import { readFileSync, readdirSync } from 'node:fs'
import { gunzipSync } from 'node:zlib'
import { chromium } from 'playwright-core'
import JSZip from 'jszip'
import * as XLSX from 'xlsx'

const asset = name => readFileSync('../assets/' + name)
// 模拟 Flutter 的按文件名读取，同时逐字节验证离线包可还原上游资源。
const pdfFiles = new Map()
for (const name of readdirSync('../assets/pdf')) {
  const data = asset('pdf/' + name)
  if (!name.endsWith('.bcmap.gz')) {
    pdfFiles.set(name.replace(/\.gz$/, ''), name.endsWith('.gz') ? gunzipSync(data) : data)
    continue
  }
  const bytes = gunzipSync(data)
  const end = bytes.indexOf(10)
  const { block, sizes } = JSON.parse(bytes.subarray(0, end))
  let cursor = end + 1
  for (const [file, size] of Object.entries(sizes)) pdfFiles.set(file, Buffer.alloc(size))
  for (let offset = 0; offset < Math.max(...Object.values(sizes)); offset += block) {
    for (const file of Object.keys(sizes)) {
      const target = pdfFiles.get(file)
      if (offset < target.length) cursor += bytes.copy(target, offset, cursor, cursor + block)
    }
  }
  assert.equal(cursor, bytes.length)
}
const pdfRoot = 'node_modules/pdfjs-dist/'
for (const name of readdirSync(pdfRoot + 'cmaps').filter(file => file.endsWith('.bcmap'))) {
  assert.deepEqual(pdfFiles.get(name), readFileSync(pdfRoot + 'cmaps/' + name), name)
}
for (const name of ['FoxitSymbol.pfb', 'FoxitDingbats.pfb', 'jbig2.wasm', 'openjpeg.wasm']) {
  const dir = name.endsWith('.wasm') ? 'wasm/' : 'standard_fonts/'
  assert.deepEqual(pdfFiles.get(name), readFileSync(pdfRoot + dir + name), name)
}
const browser = await chromium.launch({ executablePath: process.env.CHROME_EXECUTABLE })
async function open(name, bytes, expected = 'rendered', protectedFile = false, simulateFailure = false, disableWorkers = false, readerStyle = {}) {
  const page = await browser.newPage({ viewport: { width: 390, height: 720 } })
  const workers = []
  page.on('worker', worker => workers.push(worker.url()))
  page.on('pageerror', error => console.error(error))
  page.on('console', msg => { if (msg.type() === 'error') console.error(msg.text()) })
  const requests = []
  await page.route('**/*', route => {
    requests.push(route.request().url())
    return route.abort()
  })
  await page.exposeFunction('loadPdfAsset', file => {
    assert.match(file, /^[\w.-]+$/)
    return pdfFiles.get(file).toString('base64')
  })
  await page.setContent(asset('shell.html').toString())
  if (disableWorkers) await page.evaluate(() => { window.Worker = undefined })
  await page.evaluate(() => {
    window.events = []
    window.prompts = []
    window.reads = []
    window.flDocSend = async (id, key, value) => {
      if (!id && key === 'flDocEvent') return events.push(value)
      if (key === 'flDocPassword') {
        prompts.push(value)
        return flDocReply(id, value ? 'demo123' : 'wrong')
      }
      if (key === 'flDocTextBlock') {
        reads.push(value)
        return flDocReply(id, await readBlock(value))
      }
      if (key === 'flDocPdfAsset') return flDocReply(id, await loadPdfAsset(value))
      throw new Error('Unknown method ' + key)
    }
  })
  await page.evaluate(gunzipSync(asset(name + '.js.gz')).toString())
  const reader = ['text', 'markdown'].includes(name)
  if (reader) {
    const blocks = Array.isArray(bytes) ? bytes : [bytes.toString()]
    await page.exposeFunction('readBlock', index => blocks[index])
    assert(await page.evaluate(options => flDoc.begin(options), { count: blocks.length, fontSize: 16, encoding: 'utf-8', ...readerStyle }))
  }
  if (simulateFailure) {
    await page.evaluate(() => {
      const create = document.createElementNS.bind(document)
      document.createElementNS = (namespace, ...args) => {
        if (namespace.includes('MathML')) throw new Error('MathML unavailable')
        return create(namespace, ...args)
      }
      HTMLCanvasElement.prototype.getContext = () => { throw new Error('Canvas unavailable') }
    })
  }
  if (!reader) {
    if (name !== 'ppt' && bytes.readUInt32BE() === 0xd0cf11e0) {
      await page.evaluate(gunzipSync(asset('office.js.gz')).toString())
    }
    assert(await page.evaluate(([size, options]) => flDoc.begin(size, options), [bytes.length, readerStyle]))
    for (let start = 0; start < bytes.length; start += 196608) {
      const chunk = bytes.subarray(start, start + 196608)
      assert.equal(await page.evaluate(data => flDoc.append(data), chunk.toString('base64')), start + chunk.length)
    }
    assert(await page.evaluate(() => flDoc.finish()))
  }
  await page.waitForFunction(() => events.some(e => ['rendered', 'error'].includes(e.type)))
  const events = await page.evaluate(() => window.events)
  console.log(name, events)
  assert.equal(events.at(-1).type, expected)
  assert.deepEqual(await page.evaluate(() => prompts), protectedFile ? [false, true] : [])
  assert.deepEqual(requests, [])
  if (disableWorkers) assert.equal(workers.length, 0)
  else if (['pdf', 'excel', 'doc', 'markdown'].includes(name)) {
    assert.equal(workers.length, !reader && bytes.readUInt32BE() === 0xd0cf11e0 ? 2 : 1)
    assert(workers.every(url => url.startsWith('blob:')))
  }
  if (simulateFailure) {
    assert(events.some(e => e.type === 'fallback'))
    assert.match(await page.locator('.plain-text').innerText(), /根号/)
  } else {
    assert(!events.some(e => e.type === 'fallback'))
  }
  assert.equal(await page.locator('button,select,#bar').count(), 0)
  if (['pdf','doc','docx','ppt','pptx'].includes(name) && !simulateFailure && expected === 'rendered') {
    const cards = page.locator('.page-card')
    assert.equal(await cards.count(), events.at(-1).data.pageCount)
    assert.equal((await cards.first().boundingBox()).width, 376)
    await page.setViewportSize({ width: 540, height: 720 })
    await page.waitForFunction(() => document.querySelector('.page-card').clientWidth === 526)
    await page.setViewportSize({ width: 390, height: 720 })
    assert.equal(await page.evaluate(() => flDoc.goToPage(0)), false)
    for (let n = 2; n <= events.at(-1).data.pageCount; n++) {
      assert(await page.evaluate(index => flDoc.goToPage(index), n))
      await page.waitForFunction(index => document.querySelectorAll('.page-card')[index - 1].childElementCount > 0, n)
      await page.waitForFunction(index => events.at(-1).data.page === index, n)
    }
    if (['pdf', 'ppt', 'pptx'].includes(name) && await page.locator('#content').evaluate(el => el.scrollTop > el.clientHeight + 420)) {
      await page.waitForFunction(() => !document.querySelector('.page-card').firstElementChild)
      assert(await page.evaluate(() => flDoc.goToPage(1)))
      await page.waitForFunction(() => document.querySelector('.page-card').firstElementChild !== null)
    }
  }
  return page
}

try {
  const rich = await open('rtf', readFileSync('../example/samples/sample.rtf'), 'rendered', false, false, false, {
    fontSize: 16, color: '#eeeeeeff', colors: { background: '#121212ff' }
  })
  const richText = await rich.locator('#content').innerText()
  assert.match(richText, /中文 字体 \/ Café/)
  const heading = rich.locator('span', { hasText: 'Weekend Walk' }).first()
  assert.equal(await heading.evaluate(e => getComputedStyle(e).fontWeight), '700')
  assert.equal(await heading.evaluate(e => getComputedStyle(e).fontSize), '24px')
  assert.equal(await heading.evaluate(e => getComputedStyle(e).color), 'rgb(35, 101, 180)')
  assert(await rich.evaluate(() => flDoc.setFontSize(20)))
  assert.equal(await heading.evaluate(e => getComputedStyle(e).fontSize), '30px')
  assert.equal(await rich.evaluate(() => flDoc.setFontSize(7)), false)
  await rich.locator('a').click({ timeout: 2000 })
  assert.equal(await rich.evaluate(() => events.at(-1).data.href), 'https://example.org/guide')
  assert.equal(rich.url(), 'about:blank')
  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=', 'base64')
  const picture = await open('rtf', Buffer.from('{\\rtf1\\ansi Test {\\pict\\pngblip ' + png.toString('hex') + '}}'))
  assert.equal(await picture.locator('img').count(), 1)
  await picture.locator('img').evaluate(e => e.decode())
  const gbk = await open('rtf', Buffer.from(
    "\uFEFF{\\rtf1\\ansi\\ansicpg936 \\'d6\\'d0\\'ce\\'c4" +
    '{\\field{\\*\\fldinst HYPERLINK "file:///local"}{\\fldrslt local}}}'
  ))
  assert.match(await gbk.locator('#content').innerText(), /中文.*local/)
  assert.equal(await gbk.locator('a').count(), 0)
  await open('rtf', Buffer.from('invalid'), 'error')
  const md = await open('markdown', Buffer.from('# 标题\n<script>window.x=1</script>\n![alt](https://example.org/i.png) [link](https://example.org)'))
  assert.equal(await md.locator('h1').textContent(), '标题')
  assert.equal(await md.locator('script,img').count(), 0)
  await md.locator('a').click()
  assert.equal(await md.evaluate(() => events.at(-1).type), 'linkTap')
  assert.equal(md.url(), 'about:blank')
  const styled = await open('markdown', Buffer.from([
    '# 小标题', '', '> 引用', '', '行内码：\x60hello\x60', '', '    block', '',
    '|季度明细|项目名称|累计支出|项目状态|', '|---|---|---|---|',
    '|2026-12-01|' + '项目名称'.repeat(25) + '|1234567890|等待审批|'
  ].join('\n')), 'rendered', false, false, false, {
    color: '#eeeeeeff', height: 1.65,
    colors: { background:'#121212ff', inline:'#ffe100ff', block:'#333333ff', secondary:'#aaaaaaff' }
  })
  const css = (selector, property) => styled.locator(selector).first().evaluate((e, p) => getComputedStyle(e)[p], property)
  assert.equal(await css('#content', 'backgroundColor'), 'rgb(18, 18, 18)')
  assert.equal(await css('p code', 'color'), 'rgb(255, 225, 0)')
  assert.equal(await css('pre code', 'color'), 'rgb(238, 238, 238)')
  assert.equal(await css('blockquote', 'color'), 'rgb(170, 170, 170)')
  assert.equal(await css('h1', 'fontSize'), '21.28px')
  assert(await styled.evaluate(() => flDoc.setFontSize(20)))
  assert.equal(await css('h1', 'fontSize'), '26.6px')
  assert(await styled.locator('#content').evaluate(e => e.scrollWidth === e.clientWidth))
  assert(await styled.locator('.table-scroll').evaluate(e => e.scrollWidth > e.clientWidth))
  assert(await styled.locator('td').nth(1).evaluate(e => e.offsetWidth <= innerWidth * .65 + 26))
  await styled.close()
  for (const type of ['text', 'markdown']) {
    const blocks = Array.from({length: 640}, (_, i) => '# Block' + i + '\n\n' + 'a'.repeat(16360))
    const large = await open(type, blocks)
    assert(await large.evaluate(() => flDoc.setFontSize(22)))
    assert.equal(await large.evaluate(() => flDoc.setFontSize(99)), false)
    assert.equal(await large.locator('#content').evaluate(el => getComputedStyle(el).fontSize), '22px')
    assert(await large.evaluate(() => flDoc.goToPage(640)))
    await large.waitForFunction(() => document.querySelector('section:last-child').textContent.includes('Block639'))
    assert(await large.evaluate(() => flDoc.goToPage(1)))
    await large.waitForFunction(() => document.querySelector('section').textContent.includes('Block0'))
    assert(await large.evaluate(() => reads.length < 10 && document.querySelectorAll('section:not(:empty)').length <= 3))
    await large.close()
  }
  const raw = await open('text', Buffer.from('<img src=x>中文🥭'))
  assert.equal(await raw.locator('img').count(), 0)
  assert.equal(await raw.locator('#content').textContent(), '<img src=x>中文🥭')
  const book = XLSX.utils.book_new()
  for (const name of ['第一', '第二']) {
    XLSX.utils.book_append_sheet(book, XLSX.utils.aoa_to_sheet([[name, '<b>text</b>']]), name)
  }
  for (const bookType of ['xls', 'xlsx']) {
    const page = await open('excel', XLSX.write(book, { type: 'buffer', bookType }))
    assert.equal(await page.evaluate(() => flDoc.selectSheet(2)), false)
    assert(await page.evaluate(() => flDoc.selectSheet(1)))
    await page.waitForFunction(() => events.some(e => e.type === 'sheetChanged' && e.data.index === 1))
    assert.equal(await page.locator('td').first().innerText(), '第二')
    assert.equal(await page.locator('td').last().innerText(), '<b>text</b>')
  }
  const large = XLSX.utils.book_new()
  XLSX.utils.book_append_sheet(large, XLSX.utils.aoa_to_sheet(Array.from({length:135}, (_, i) => [i])))
  const rows = await open('excel', XLSX.write(large, { type: 'buffer', bookType: 'xlsx' }))
  assert.equal(await rows.evaluate(() => events.some(e => e.type === 'pageChanged')), false)
  await rows.locator('#content').evaluate(el => { el.scrollTop = el.scrollHeight })
  await rows.locator('td').filter({ hasText: /^134$/ }).waitFor()
  assert.equal(await rows.locator('td').last().innerText(), '134')
  await open('pdf', Buffer.from('invalid'), 'error')
  for (const ext of ['xlsx', 'pdf']) {
    await open(ext === 'xlsx' ? 'excel' : ext, readFileSync('../example/samples/protected.' + ext), 'rendered', true, false, true)
  }
  for (const ext of ['docx', 'pdf']) {
    const sample = readFileSync('../example/samples/symbols.' + ext)
    const page = await open(ext, sample)
    if (ext === 'docx') {
      const text = await page.locator('#content').textContent()
      for (const symbol of '²³√∛∜−π∠∑≠≥×∫') assert(text.includes(symbol), symbol)
      for (const tag of ['msqrt','mroot','mfrac','msup']) assert(await page.locator(tag).count(), tag)
    }
    if (process.env.PREVIEW_DIR) await page.screenshot({ path: process.env.PREVIEW_DIR + '/math-' + ext + '.png' })
    await open(ext, sample, 'rendered', false, true)
  }
  const zip = await JSZip.loadAsync(readFileSync('../example/samples/sample.docx'))
  const xml = await zip.file('word/document.xml').async('string')
  // 自动行距 60/240 曾让大字号正文的多行文字叠在一起。覆盖直接设置和段落样式。
  const styles = await zip.file('word/styles.xml').async('string')
  const tight = '<w:spacing w:line="60" w:lineRule="auto"/>'
  const style = '<w:style w:type="paragraph" w:styleId="Tight"><w:pPr>' + tight + '</w:pPr></w:style>'
  zip.file('word/styles.xml', styles.replace('</w:styles>', style + '</w:styles>'))
  const spacingCases = [
    tight, '<w:pStyle w:val="Tight"/>', '<w:spacing w:line="300" w:lineRule="auto"/>',
    '<w:spacing w:line="360" w:lineRule="exact"/>'
  ].map(props => '<w:p><w:pPr>' + props + '</w:pPr><w:r><w:rPr><w:sz w:val="28"/></w:rPr>' +
    '<w:t>第一行</w:t><w:br/><w:t>第二行</w:t></w:r></w:p>').join('')
  zip.file('word/document.xml', xml.replace('<w:body>', '<w:body>' + spacingCases))
  const spacing = await open('docx', await zip.generateAsync({ type: 'nodebuffer' }))
  const heights = await spacing.locator('section.docx article > p').evaluateAll(nodes =>
    nodes.slice(0, 4).map(p => {
      const span = p.querySelector('span')
      const style = getComputedStyle(span)
      return [parseFloat(style.lineHeight), parseFloat(style.fontSize), p.offsetHeight]
    }))
  assert.equal(heights.length, 4)
  for (const [line, font, height] of heights.slice(0, 2)) {
    assert(line >= font && height >= 2 * font)
  }
  assert(Math.abs(heights[2][0] / heights[2][1] - 1.25) < 0.01)
  assert.equal(heights[3][0], 24)
  zip.file('word/styles.xml', styles)
  const paragraphs = Array.from({ length: 160 }, (_, i) => '<w:p><w:r><w:t>第' + i + '段</w:t></w:r></w:p>').join('')
  zip.file('word/document.xml', xml.replace('<w:body>', '<w:body>' + paragraphs))
  const longDoc = await open('docx', await zip.generateAsync({ type: 'nodebuffer' }))
  assert(await longDoc.locator('.page-card').count() > 1)
  assert.equal(await longDoc.getByText('第159段', {exact:true}).count(), 1)
  await longDoc.evaluate(() => { document.querySelector('#content').scrollTop = 0 })
  await longDoc.waitForFunction(() => events.at(-1).data.page === 1)
  const many = Array.from({ length: 600 }, (_, i) => '<w:p><w:r><w:t>段落' + i + '</w:t></w:r></w:p>').join('')
  zip.file('word/document.xml', xml.replace('<w:body>', '<w:body>' + many))
  const chunked = await open('docx', await zip.generateAsync({ type: 'nodebuffer' }))
  await chunked.getByText('段落599', { exact: true }).waitFor()
  await chunked.waitForFunction(() => !document.querySelector('.page-card').firstElementChild)
  assert(await chunked.evaluate(() => flDoc.goToPage(1)))
  await chunked.getByText('段落0', { exact: true }).waitFor()
  assert(await chunked.locator('section.docx article > p').count() < 300)
  const paths = process.argv.slice(2)
  if (!paths.length) {
    for (const ext of ['doc', 'ppt', 'docx', 'pdf', 'pptx', 'xlsx', 'md']) paths.push('../example/samples/sample.' + ext)
  }
  for (const ext of ['pdf', 'docx', 'pptx', 'xlsx']) paths.push('../example/samples/protected.' + ext)
  for (const path of paths) {
    const ext = path.split('.').pop()
    const page = await open(({ txt: 'text', md: 'markdown', xls: 'excel', xlsx: 'excel' })[ext] || ext, readFileSync(path), 'rendered', path.includes('/protected.'))
    if (process.env.PREVIEW_DIR) await page.screenshot({ path: process.env.PREVIEW_DIR + '/' + ext + '.png' })
  }
} finally {
  await browser.close()
}
