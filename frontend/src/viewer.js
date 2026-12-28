import { enableSelection } from './selection.js'

export const content = document.getElementById('content')
export const nextFrame = () => new Promise(resolve => requestAnimationFrame(resolve))
// 宿主只需提供一个单向字符串通道。id 0 为无须回复的事件。
const pending = new Map()
let serial = 0
window.flDocReply = (id, value) => {
  const resolve = pending.get(id)
  pending.delete(id)
  resolve?.(value)
  return true
}

export function request(method, value) {
  return new Promise((resolve, reject) => {
    const id = ++serial
    pending.set(id, resolve)
    try {
      window.flDocSend(id, method, value)
    } catch (error) {
      pending.delete(id)
      reject(error)
    }
  })
}

export const emit = (type, data = {}) =>
  window.flDocSend(0, 'flDocEvent', { type, data })

export async function requestPassword(retry) {
  const password = await request('flDocPassword', retry)
  if (!password) throw new Error('Password entry cancelled')
  return password
}

export function fail(error) {
  emit('error', { code: 'render', message: String(error?.message || error).slice(0, 300) })
}

export function installInteractions() {
  enableSelection(content)
  document.addEventListener('click', event => {
    const link = event.target.closest('a')
    if (!link) return
    event.preventDefault()
    event.stopImmediatePropagation()
    emit('linkTap', { href: link.getAttribute('href') || '' })
  }, true)
}

export function install(render) {
  let bytes, options, offset = 0
  installInteractions()
  window.flDoc = {
    begin(size, config) {
      options = config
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
        .then(data => render(data, options))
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
