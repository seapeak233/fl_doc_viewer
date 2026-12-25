import MarkdownIt from 'markdown-it'
import { handle } from './worker-handler.js'

handle(({ bytes }) => {
  const md = new MarkdownIt({ html: false })
  // 仅显示内嵌的位图，外部图片只显示替代文字。
  const image = md.renderer.rules.image
  md.renderer.rules.image = (tokens, index, ...rest) => {
    const token = tokens[index]
    return /^data:image\/(png|jpe?g|gif|webp);base64,/i.test(token.attrGet('src'))
      ? image(tokens, index, ...rest) : md.utils.escapeHtml(token.content)
  }
  return md.render(new TextDecoder().decode(bytes))
})
