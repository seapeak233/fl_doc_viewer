import { parseMsDoc, renderMsDoc, mountMsDoc } from '@file-viewer/doc'
import { content, install } from './viewer.js'

install(bytes => {
  const rendered = renderMsDoc(parseMsDoc(bytes.buffer))
  mountMsDoc(content, rendered)
  const pages = rendered.layoutPages
  if (pages?.length) {
    const root = content.querySelector('.msdoc-root')
    const width = Math.max(...pages.map(page => page.width))
    const fit = () => { root.style.zoom = Math.min(1, content.clientWidth / width) }
    fit()
    new ResizeObserver(fit).observe(content)
    return { pageCount: pages.length }
  }
  return {}
})
