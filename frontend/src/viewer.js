export const content = document.getElementById('content')
export const bar = document.getElementById('bar')
export const emit = (type, data = {}) =>
  window.flutter_inappwebview.callHandler('flDocEvent', { type, data })

export async function requestPassword(retry) {
  const password = await window.flutter_inappwebview.callHandler('flDocPassword', retry)
  if (!password) throw new Error('已取消输入')
  return password
}

function fail(error) {
  emit('error', { code: 'render', message: String(error?.message || error).slice(0, 300) })
}

export function install(render) {
  let bytes, offset = 0
  document.addEventListener('click', event => {
    const link = event.target.closest('a')
    if (!link) return
    event.preventDefault()
    event.stopImmediatePropagation()
    emit('linkTap', { href: link.getAttribute('href') || '' })
  }, true)
  window.flDoc = {
    begin(size) {
      bytes = new Uint8Array(size)
      return true
    },
    append(chunk) {
      const binary = atob(chunk)
      for (let i = 0; i < binary.length; i++) bytes[offset++] = binary.charCodeAt(i)
      return offset
    },
    finish() {
      if (offset !== bytes.length) return false
      const data = bytes
      bytes = null
      Promise.resolve()
        .then(() => window.openOfficeBytes ? window.openOfficeBytes(data, requestPassword) : data)
        .then(render)
        .then(info => emit('rendered', info))
        .catch(fail)
      return true
    }
  }
}

// 每次只画当前页。禁用按钮，避免同一 canvas 上并发渲染。
export async function paginate(count, draw) {
  if (!count) throw new Error('没有可预览的页面')
  const previous = document.createElement('button')
  const next = document.createElement('button')
  const label = document.createElement('span')
  previous.textContent = '‹'
  next.textContent = '›'
  previous.ariaLabel = '上一页'
  next.ariaLabel = '下一页'
  bar.append(previous, label, next)
  async function show(page) {
    previous.disabled = next.disabled = true
    await draw(page)
    content.scrollTo(0, 0)
    label.textContent = page + ' / ' + count
    previous.disabled = page === 1
    next.disabled = page === count
    previous.onclick = () => show(page - 1).catch(fail)
    next.onclick = () => show(page + 1).catch(fail)
    emit('pageChanged', { page, pageCount: count })
  }
  await show(1)
  return { pageCount: count }
}

// 仅在版面绘制失败且仍能提取正文时使用。明确告知宿主排版已丢失。
export function showText(text, page) {
  const article = document.createElement('article')
  article.className = 'plain-text'
  article.textContent = text
  content.replaceChildren(article)
  emit('fallback', { mode: 'text', page })
}
