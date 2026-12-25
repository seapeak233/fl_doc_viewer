import { renderAsync } from 'docx-preview'
import JSZip from 'jszip'
import { content, install, showText } from './viewer.js'

// 保留公式层级。单纯拼接 m:t 会把分数 1/2 错显示为 12。
function readText(node) {
  const children = [...node.children]
  const part = name => readText(children.find(child => child.localName === name) || { children: [] })
  switch (node.localName) {
    case 't': return node.textContent
    case 'tab': return '\t'
    case 'br': case 'cr': return '\n'
    case 'del': case 'moveFrom': return ''
    case 'f': return '(' + part('num') + ')/(' + part('den') + ')'
    case 'sSup': return part('e') + '^(' + part('sup') + ')'
    case 'sSub': return part('e') + '_(' + part('sub') + ')'
    case 'rad': {
      const degree = part('deg')
      const root = degree === '3' ? '∛' : degree === '4' ? '∜' : degree && degree !== '2' ? degree + '次根号' : '√'
      return root + '(' + part('e') + ')'
    }
    default: return children.map(readText).join('') + (node.localName === 'p' ? '\n' : '')
  }
}

async function bodyText(bytes) {
  const zip = await JSZip.loadAsync(bytes)
  const xml = await zip.file('word/document.xml')?.async('string')
  if (!xml || /<!DOCTYPE/i.test(xml)) return ''
  const doc = new DOMParser().parseFromString(xml, 'application/xml')
  const body = doc.getElementsByTagNameNS('*', 'body')[0]
  return body && !doc.querySelector('parsererror') ? readText(body).trim() : ''
}

install(async bytes => {
  try {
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
  } catch (error) {
    const text = await bodyText(bytes).catch(() => '')
    if (!text) throw error
    showText(text)
    return { fallback: 'text' }
  }
})
