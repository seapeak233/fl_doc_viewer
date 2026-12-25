export const content = document.getElementById('content')
export const nextFrame = () => new Promise(resolve => requestAnimationFrame(resolve))
export const emit = (type, data = {}) =>
  window.flutter_inappwebview.callHandler('flDocEvent', { type, data })

export async function requestPassword(retry) {
  const password = await window.flutter_inappwebview.callHandler('flDocPassword', retry)
  if (!password) throw new Error('已取消输入')
  return password
}

export function fail(error) {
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
      nextFrame()
        .then(() => window.openOfficeBytes ? window.openOfficeBytes(data, requestPassword) : data)
        .then(render)
        .then(info => emit('rendered', info))
        .catch(fail)
      return true
    }
  }
}

// 仅在版面绘制失败且仍能提取正文时使用。明确告知宿主排版已丢失。
export function showText(text, page, target = content) {
  const article = document.createElement('article')
  article.className = 'plain-text'
  article.textContent = text
  target.replaceChildren(article)
  emit('fallback', { mode: 'text', page })
}
