import { getDocument, PasswordResponses, GlobalWorkerOptions } from 'pdfjs-dist/legacy/build/pdf.min.mjs'
import { pageList } from './pages.js'
import { startWorker } from './worker.js'
import { content, install, requestPassword, showText } from './viewer.js'

class LocalAssets {
  async fetch({ filename }) {
    const data = await window.flutter_inappwebview.callHandler('flDocPdfAsset', filename)
    if (!data) throw new Error('缺少 PDF 资源')
    return Uint8Array.from(atob(data), char => char.charCodeAt(0))
  }
}

install(async bytes => {
  GlobalWorkerOptions.workerPort = await startWorker()
  const task = getDocument({
    data: bytes, BinaryDataFactory: LocalAssets, useWorkerFetch: false,
    // 普通标准字体使用系统替代，离线包只需提供 Symbol 和 ZapfDingbats。
    useSystemFonts: true, isEvalSupported: false, enableXfa: false, cMapPacked: true
  })
  task.onPassword = (update, reason) => {
    requestPassword(reason === PasswordResponses.INCORRECT_PASSWORD).then(update, update)
  }
  const pdf = await task.promise
  const first = (await pdf.getPage(1)).getViewport({ scale: 1 })
  return pageList(pdf.numPages, first.width / first.height, async (host, number) => {
    const canvas = document.createElement('canvas')
    const page = await pdf.getPage(number)
    const { width, height } = page.getViewport({ scale: 1 })
    // 跳转到远处时，上方占位页可能刚取得实际纸张尺寸。保持正在阅读的页面位置。
    const ratio = width / height
    if (Math.abs(parseFloat(host.style.aspectRatio) - ratio) > 0.00001) {
      const before = host.getBoundingClientRect()
      const above = before.bottom <= content.getBoundingClientRect().top
      const top = content.scrollTop
      host.style.aspectRatio = String(ratio)
      if (above) content.scrollTop = top + host.getBoundingClientRect().height - before.height
    }
    const target = Math.max(1200, content.clientWidth * devicePixelRatio)
    const scale = Math.min(target / width, Math.sqrt(6000000 / (width * height)), 8192 / Math.max(width, height))
    const viewport = page.getViewport({ scale })
    canvas.width = Math.ceil(viewport.width)
    canvas.height = Math.ceil(viewport.height)
    try {
      host.replaceChildren(canvas)
      await page.render({ canvas, viewport }).promise
    } catch (error) {
      const { items } = await page.getTextContent()
      const text = items.map(item => (item.str || '') + (item.hasEOL ? '\n' : '')).join('').trim()
      if (!text) throw error
      showText(text, number, host)
    } finally {
      page.cleanup()
    }
  })
})
