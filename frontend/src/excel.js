import { content, emit, fail, install, nextFrame } from './viewer.js'
import { processor } from './worker.js'

async function tableFor({ columns, values, start }) {
  const table = document.createElement('table')
  const header = table.createTHead().insertRow()
  for (const label of ['', ...columns]) {
    const th = document.createElement('th')
    th.textContent = label
    header.append(th)
  }
  const body = table.createTBody()
  let budget = 0
  for (const [i, row] of values.entries()) {
    const tr = body.insertRow()
    const th = document.createElement('th')
    th.textContent = start + i + 1
    tr.append(th)
    for (const value of row) {
      const td = tr.insertCell()
      if (Array.isArray(value)) [td.textContent, td.colSpan, td.rowSpan] = value
      else td.textContent = value
      if (++budget % 400 === 0) await nextFrame()
    }
  }
  return table
}

install(async bytes => {
  content.className = 'sheet'
  const worker = await processor()
  let current = -1, count = 0, sheets, busy = false
  async function show(index, page, bytes) {
    busy = true
    try {
      const data = await worker.call({ bytes, index, page })
      const table = await tableFor(data)
      content.replaceChildren(table)
      content.scrollTo(0, 0)
      sheets = data.names
      count = data.pageCount
      if (index !== current) emit('sheetChanged', { name: sheets[index], index, pageCount: count })
      current = index
      emit('pageChanged', { page, pageCount: count })
    } finally {
      busy = false
    }
  }
  await show(0, 1, bytes)
  window.flDoc.selectSheet = index => {
    if (busy || !Number.isInteger(index) || index < 0 || index >= sheets.length) return false
    show(index, 1).catch(fail)
    return true
  }
  window.flDoc.goToPage = page => {
    if (busy || !Number.isInteger(page) || page < 1 || page > count) return false
    show(current, page).catch(fail)
    return true
  }
  return { sheets }
})
