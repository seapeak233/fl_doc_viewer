import { content, emit, fail, interceptLinks, nextFrame, request } from './viewer.js'
import { track } from './pages.js'

// 只请求当前块及相邻块。快速跳转时丢弃过期结果，Worker 串行复用。
export function installReader(createWorker) {
  interceptLinks()
  window.flDoc = {
    begin(options) {
      render(options, createWorker).then(info => emit('rendered', info)).catch(fail)
      return true
    }
  }
}

async function render({ count, encoding, fontSize, family, color, height }, createWorker) {
  const worker = createWorker && await createWorker()
  content.className = worker ? 'reader article' : 'reader text'
  const style = content.style
  style.fontSize = fontSize + 'px'
  if (family) style.fontFamily = family
  if (color) style.color = color
  if (height) style.lineHeight = height

  const pages = []
  const fragment = document.createDocumentFragment()
  for (let i = 0; i < count; i++) {
    const host = document.createElement('section')
    host.style.height = '2048px'
    fragment.append(host)
    pages.push(host)
    if (i % 400 === 399) await nextFrame()
  }
  content.replaceChildren(fragment)
  const loaded = new Set()
  let current = 0, running = false

  function resize(index, update) {
    // 视口上方的占位块换成真实排版后，保持当前阅读位置。
    const host = pages[index]
    const above = host.getBoundingClientRect().bottom <= content.getBoundingClientRect().top
    const top = content.scrollTop
    const before = host.offsetHeight
    update(host)
    if (above) content.scrollTop = top + host.offsetHeight - before
  }

  async function draw(index) {
    const text = await request('flDocTextBlock', index)
    if (typeof text !== 'string') throw new Error('无法读取文本块')
    if (Math.abs(current - index) > 1) return
    const html = worker && await worker.call({ text })
    if (Math.abs(current - index) > 1) return
    resize(index, host => {
      host.style.height = ''
      if (worker) host.innerHTML = html
      else host.textContent = text
    })
    loaded.add(index)
  }

  async function pump() {
    if (running) return
    running = true
    try {
      while (true) {
        for (const i of loaded) {
          if (Math.abs(current - i) <= 1) continue
          resize(i, host => {
            host.style.height = Math.min(4096, host.offsetHeight) + 'px'
            host.replaceChildren()
          })
          loaded.delete(i)
        }
        const index = [current, current + 1, current - 1].find(i => pages[i] && !loaded.has(i))
        if (index === undefined) break
        await nextFrame()
        await draw(index)
      }
    } catch (error) {
      fail(error)
    } finally {
      running = false
    }
  }

  await draw(0)
  window.flDoc.setFontSize = size => {
    if (!Number.isFinite(size) || size < 8 || size > 72) return false
    const host = pages[current]
    const offset = (content.scrollTop - host.offsetTop) / host.offsetHeight
    style.fontSize = size + 'px'
    content.scrollTop = host.offsetTop + offset * host.offsetHeight
    emit('fontSizeChanged', { fontSize: size })
    return true
  }
  track(pages, index => {
    current = index
    pump()
  })
  return { encoding, fontSize, pageCount: count }
}
