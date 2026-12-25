import { renderAsync } from 'docx-preview'
import { wordPages } from './pages.js'
import JSZip from 'jszip'
import { content, install, showText } from './viewer.js'

// docx-preview 将自动行距转换为无单位倍数（如 60/240 = 0.25）。
// 浏览器没有 Word 的行网格约束，过小的倍数会让相邻行重叠。
function normalizeLineSpacing(wrapper) {
  function adjust(style) {
    const height = style?.lineHeight
    // 带单位的固定值和 calc() 不参与倍数比较。
    if (height && Number(height) < 1) style.lineHeight = '1.5'
  }
  for (const sheet of content.querySelectorAll('style')) {
    for (const rule of sheet.sheet?.cssRules ?? []) adjust(rule.style)
  }
  for (const paragraph of wrapper.querySelectorAll('p[style]')) {
    if (paragraph.style.lineHeight && paragraph.textContent.trim()) adjust(paragraph.style)
  }
}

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
      ignoreLastRenderedPageBreak: false, renderAltChunks: false, renderComments: false, renderChanges: false
    })
    const wrapper = content.querySelector('.docx-wrapper')
    normalizeLineSpacing(wrapper)
    const pages = [...wrapper.querySelectorAll('section.docx')]
    return wordPages(pages)
  } catch (error) {
    const text = await bodyText(bytes).catch(() => '')
    if (!text) throw error
    showText(text)
    return { fallback: 'text' }
  }
})
