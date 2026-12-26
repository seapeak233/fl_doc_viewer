import { content } from './viewer.js'

export function applyReaderStyle({ fontSize, family, color, height, colors }) {
  const style = content.style
  style.fontSize = fontSize + 'px'
  if (family) style.fontFamily = family
  if (color) style.color = color
  if (height) style.lineHeight = height
  for (const key of ['background', 'block', 'border', 'secondary', 'link', 'inline']) {
    if (colors?.[key]) style.setProperty('--' + key, colors[key])
  }
  return style
}
