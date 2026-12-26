import { read, utils } from 'xlsx'
import { handle } from './worker-handler.js'

let book, names
handle(({ bytes, index, page }) => {
  if (bytes) {
    const signature = new DataView(bytes.buffer).getUint32(0)
    if (signature !== 0x504b0304 && signature !== 0xd0cf11e0) throw new Error('Invalid workbook')
    book = read(bytes, { type: 'array', cellHTML: false, cellFormula: false })
    names = book.SheetNames.filter((_, i) => !book.Workbook?.Sheets?.[i]?.Hidden)
    if (!names.length) throw new Error('No visible worksheets')
  }
  const sheet = book.Sheets[names[index]]
  const { s, e } = utils.decode_range(sheet['!ref'] || 'A1')
  if (s.c < 0 || s.r < 0 || e.c < s.c || e.r < s.r || e.c >= 16384 || e.r >= 1048576) {
    throw new Error('Invalid worksheet range')
  }
  const rows = Math.max(1, Math.min(100, Math.floor(8000 / (e.c - s.c + 1))))
  const pageCount = Math.ceil((e.r - s.r + 1) / rows)
  const start = s.r + rows * (page - 1)
  const end = Math.min(e.r, start + rows - 1)
  const columns = Array.from({ length: e.c - s.c + 1 }, (_, col) => utils.encode_col(s.c + col))
  // 跨页合并区域在每页显示一次左上角的值。
  const spans = new Map()
  for (const merge of sheet['!merges'] || []) {
    const top = Math.max(start, merge.s.r)
    const bottom = Math.min(end, merge.e.r)
    const left = Math.max(s.c, merge.s.c)
    const right = Math.min(e.c, merge.e.c)
    if (top > bottom || left > right) continue
    for (let r = top; r <= bottom; r++) {
      for (let c = left; c <= right; c++) spans.set(r * 16384 + c, null)
    }
    spans.set(top * 16384 + left, { origin: merge.s, height: bottom - top + 1, width: right - left + 1 })
  }
  const values = []
  for (let r = start; r <= end; r++) {
    const row = []
    for (let c = s.c; c <= e.c; c++) {
      const span = spans.get(r * 16384 + c)
      if (span === null) continue
      const cell = sheet[utils.encode_cell(span?.origin || { r, c })]
      const text = cell ? utils.format_cell(cell) : ''
      row.push(span ? [text, span.width, span.height] : text)
    }
    values.push(row)
  }
  return { names, pageCount, columns, values, start }
})
