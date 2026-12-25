import { strict as assert } from 'node:assert'
import { readFileSync } from 'node:fs'
import { gunzipSync } from 'node:zlib'
import { chromium } from 'playwright-core'
import * as XLSX from 'xlsx'

const browser = await chromium.launch({ executablePath: process.env.CHROME_EXECUTABLE })
const asset = name => readFileSync('../assets/' + name)
async function open(name, bytes, expected = 'rendered', protectedFile = false, simulateFailure = false) {
  const page = await browser.newPage({ viewport: { width: 390, height: 720 } })
  page.on('pageerror', error => console.error(error))
  page.on('console', msg => { if (msg.type() === 'error') console.error(msg.text()) })
  const requests = []
  await page.route('**/*', route => {
    requests.push(route.request().url())
    return route.abort()
  })
  await page.exposeFunction('loadPdfAsset', file => {
    assert.match(file, /^[\w.-]+$/)
    return asset('pdf/' + file).toString('base64')
  })
  await page.setContent(asset('shell.html').toString())
  await page.evaluate(() => {
    window.events = []
    window.prompts = []
    window.flutter_inappwebview = {
      callHandler: async (key, value) => key === 'flDocEvent'
        ? events.push(value)
        : key === 'flDocPassword' ? (prompts.push(value), value ? 'demo123' : 'wrong')
          : loadPdfAsset(value)
    }
  })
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
  await page.evaluate(gunzipSync(asset(name + '.js.gz')).toString())
  if (name !== 'ppt' && bytes.readUInt32BE() === 0xd0cf11e0) {
    await page.evaluate(gunzipSync(asset('office.js.gz')).toString())
  }
  assert(await page.evaluate(size => flDoc.begin(size), bytes.length))
  for (let start = 0; start < bytes.length; start += 196608) {
    const chunk = bytes.subarray(start, start + 196608)
    assert.equal(await page.evaluate(data => flDoc.append(data), chunk.toString('base64')), start + chunk.length)
  }
  assert(await page.evaluate(() => flDoc.finish()))
  await page.waitForFunction(() => events.some(e => ['rendered', 'error'].includes(e.type)))
  const events = await page.evaluate(() => window.events)
  console.log(name, events)
  assert.equal(events.at(-1).type, expected)
  assert.deepEqual(await page.evaluate(() => prompts), protectedFile ? [false, true] : [])
  assert.deepEqual(requests, [])
  if (simulateFailure) {
    assert(events.some(e => e.type === 'fallback'))
    assert.match(await page.locator('.plain-text').innerText(), /根号/)
  } else {
    assert(!events.some(e => e.type === 'fallback'))
  }
  if (name === 'pdf' || name === 'ppt' || name === 'pptx') {
    for (let n = 2; n <= events.at(-1).data.pageCount; n++) {
      await page.locator('#bar button').last().click()
      await page.waitForFunction(index => events.at(-1).data.page === index, n)
    }
  }
  return page
}

try {
  const md = await open('markdown', Buffer.from('# 标题\n<script>window.x=1</script>\n![alt](https://example.org/i.png) [link](https://example.org)'))
  assert.equal(await md.locator('h1').textContent(), '标题')
  assert.equal(await md.locator('script,img').count(), 0)
  await md.locator('a').click()
  assert.equal(await md.evaluate(() => events.at(-1).type), 'linkTap')
  assert.equal(md.url(), 'about:blank')
  const book = XLSX.utils.book_new()
  for (const name of ['第一', '第二']) {
    XLSX.utils.book_append_sheet(book, XLSX.utils.aoa_to_sheet([[name, '<b>text</b>']]), name)
  }
  for (const bookType of ['xls', 'xlsx']) {
    const page = await open('excel', XLSX.write(book, { type: 'buffer', bookType }))
    await page.locator('select').selectOption({ index: 1 })
    assert.equal(await page.locator('td').first().innerText(), '第二')
    assert.equal(await page.locator('td').last().innerText(), '<b>text</b>')
  }
  await open('pdf', Buffer.from('invalid'), 'error')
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
  const paths = process.argv.slice(2)
  if (!paths.length) {
    for (const ext of ['doc', 'ppt', 'docx', 'pdf', 'pptx', 'xlsx', 'md']) paths.push('../example/samples/sample.' + ext)
  }
  for (const ext of ['pdf', 'docx', 'pptx', 'xlsx']) paths.push('../example/samples/protected.' + ext)
  for (const path of paths) {
    const ext = path.split('.').pop()
    const page = await open(({ md: 'markdown', xls: 'excel', xlsx: 'excel' })[ext] || ext, readFileSync(path), 'rendered', path.includes('/protected.'))
    if (process.env.PREVIEW_DIR) await page.screenshot({ path: process.env.PREVIEW_DIR + '/' + ext + '.png' })
  }
} finally {
  await browser.close()
}
