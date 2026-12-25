import { init } from 'pptx-preview'
import { content, install, paginate } from './viewer.js'

install(async bytes => {
  content.className = 'slides'
  const width = 960
  const viewer = init(content, { width, mode: 'slide' })
  await viewer.load(bytes.buffer)
  const fit = () => { viewer.wrapper.style.zoom = content.clientWidth / width }
  fit()
  new ResizeObserver(fit).observe(content)
  return paginate(viewer.slideCount, page => viewer.renderSingleSlide(page - 1))
})
