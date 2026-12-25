import { mountMsDoc } from '@file-viewer/doc'
import { processOnce } from './worker.js'
import { content, install } from './viewer.js'
import { wordPages } from './pages.js'

install(async bytes => {
  mountMsDoc(content, await processOnce(bytes))
  const root = content.querySelector('.msdoc-root')
  const pages = [...root.querySelectorAll(':scope > .msdoc-layout-page')]
  if (pages.length) return wordPages(pages)
  // 先处理显式分页符，再由 wordPages 对长正文分段。
  const breaks = [...root.querySelectorAll('.msdoc-page-break')]
  let current = root
  const sections = [root]
  for (const marker of breaks) {
    if (!current.contains(marker)) continue
    const range = document.createRange()
    range.setStartAfter(marker)
    range.setEnd(current, current.childNodes.length)
    const next = current.cloneNode(false)
    next.append(range.extractContents())
    marker.remove()
    current.after(next)
    sections.push(next)
    current = next
  }
  return wordPages(sections)
})
