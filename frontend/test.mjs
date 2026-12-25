import { strict as assert } from 'node:assert'
import { readFileSync } from 'node:fs'
import { gunzipSync } from 'node:zlib'
import { chromium } from 'playwright-core'
import * as XLSX from 'xlsx'

const browser = await chromium.launch({ executablePath: process.env.CHROME_EXECUTABLE })
const asset = name => readFileSync('../assets/' + name)
async function open(name, bytes, expected = 'rendered') {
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
    window.flutter_inappwebview = {
      callHandler: async (key, value) => key === 'flDocEvent'
        ? events.push(value) : loadPdfAsset(value)
    }
  })
  await page.evaluate(gunzipSync(asset(name + '.js.gz')).toString())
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
  assert.deepEqual(requests, [])
  if (events.at(-1).data.pageCount > 1) {
    await page.locator('#bar button').last().click()
    await page.waitForFunction(() => events.at(-1).data.page === 2)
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
  const paths = process.argv.slice(2)
  if (!paths.length) {
    for (const ext of ['docx', 'pdf', 'pptx', 'xlsx', 'md']) paths.push('../example/samples/sample.' + ext)
  }
  for (const path of paths) {
    const ext = path.split('.').pop()
    const page = await open(({ md: 'markdown', xls: 'excel', xlsx: 'excel' })[ext] || ext, readFileSync(path))
    if (process.env.PREVIEW_DIR) await page.screenshot({ path: process.env.PREVIEW_DIR + '/' + ext + '.png' })
  }
} finally {
  await browser.close()
}
