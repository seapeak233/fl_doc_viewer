import { read, utils } from 'xlsx'
import { bar, content, emit, install, paginate } from './viewer.js'

install(async bytes => {
  // SheetJS 也会把任意文本当 CSV，先检查 ZIP 或 OLE 文件头。
  const signature = new DataView(bytes.buffer).getUint32(0)
  if (signature !== 0x504b0304 && signature !== 0xd0cf11e0) throw new Error('无效的工作簿')
  const book = read(bytes, { type: 'array', cellHTML: false, cellFormula: false })
  const names = book.SheetNames.filter((_, index) => !book.Workbook?.Sheets?.[index]?.Hidden)
  if (!names.length) throw new Error('没有可见工作表')
  content.className = 'sheet'
  const tabs = document.createElement('select')
  tabs.ariaLabel = '工作表'
  names.forEach(name => tabs.add(new Option(name)))
  async function select() {
    const name = names[tabs.selectedIndex]
    const sheet = book.Sheets[name]
    const { s, e } = utils.decode_range(sheet['!ref'] || 'A1')
    if (s.c < 0 || s.r < 0 || e.c < s.c || e.r < s.r || e.c >= 16384 || e.r >= 1048576) {
      throw new Error('无效的工作表范围')
    }
    // 避免为稀疏表格一次性创建大量 DOM 节点。
    const rows = Math.max(1, Math.min(100, Math.floor(8000 / (e.c - s.c + 1))))
    const pageCount = Math.ceil((e.r - s.r + 1) / rows)
    bar.replaceChildren(tabs)
    emit('sheetChanged', { name, index: tabs.selectedIndex, pageCount })
    await paginate(pageCount, page => {
      const table = document.createElement('table')
      const header = table.createTHead().insertRow()
      header.append(document.createElement('th'))
      for (let col = s.c; col <= e.c; col++) {
        const head = document.createElement('th')
        head.textContent = utils.encode_col(col)
        header.append(head)
      }
      const start = s.r + rows * (page - 1)
      const end = Math.min(e.r, start + rows - 1)
      // 跨页合并区域在每页显示一次左上角的值。
      const spans = new Map()
      for (const merge of sheet['!merges'] || []) {
        const top = Math.max(start, merge.s.r)
        const bottom = Math.min(end, merge.e.r)
        const left = Math.max(s.c, merge.s.c)
        const right = Math.min(e.c, merge.e.c)
        if (top > bottom || left > right) continue
        for (let r = top; r <= bottom; r++) {
          for (let c = left; c <= right; c++) {
            spans.set(r * 16384 + c, null)
          }
        }
        spans.set(top * 16384 + left, { origin: merge.s, height: bottom - top + 1, width: right - left + 1 })
      }
      const body = table.createTBody()
      for (let row = start; row <= end; row++) {
        const tr = body.insertRow()
        const number = document.createElement('th')
        number.textContent = row + 1
        tr.append(number)
        for (let col = s.c; col <= e.c; col++) {
          const span = spans.get(row * 16384 + col)
          if (span === null) continue
          const cell = sheet[utils.encode_cell(span?.origin || { r: row, c: col })]
          const td = tr.insertCell()
          if (span) {
            td.rowSpan = span.height
            td.colSpan = span.width
          }
          td.textContent = cell ? utils.format_cell(cell) : ''
        }
      }
      content.replaceChildren(table)
    })
  }
  tabs.onchange = () => select().catch(error => emit('error', { code: 'render', message: error.message }))
  await select()
  return { sheets: names }
})
