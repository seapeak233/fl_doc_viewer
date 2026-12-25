import { renderAsync } from 'docx-preview'
import { content, install } from './viewer.js'

install(async bytes => {
  await renderAsync(bytes, content, undefined, {
    renderAltChunks: false, renderComments: false, renderChanges: false
  })
  const wrapper = content.querySelector('.docx-wrapper')
  const pages = [...wrapper.querySelectorAll('section.docx')]
  if (!pages.length) throw new Error('没有可预览的页面')
  const width = Math.max(...pages.map(page => page.offsetWidth))
  const fit = () => { wrapper.style.zoom = Math.min(1, content.clientWidth / width) }
  fit()
  new ResizeObserver(fit).observe(content)
  return { pageCount: pages.length }
})
