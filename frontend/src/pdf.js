import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs'
import { WorkerMessageHandler } from 'pdfjs-dist/legacy/build/pdf.worker.mjs'
import { content, install, paginate } from './viewer.js'

// 使用 PDF.js 内置的同线程回退，避免 WebView 从 URL 启动模块 worker。
globalThis.pdfjsWorker = { WorkerMessageHandler }

class LocalAssets {
  async fetch({ filename }) {
    const data = await window.flutter_inappwebview.callHandler('flDocPdfAsset', filename)
    if (!data) throw new Error('缺少 PDF 资源')
    return Uint8Array.from(atob(data), char => char.charCodeAt(0))
  }
}

install(async bytes => {
  const pdf = await getDocument({
    data: bytes, BinaryDataFactory: LocalAssets, useWorkerFetch: false,
    isEvalSupported: false, enableXfa: false, cMapPacked: true
  }).promise
  const canvas = document.createElement('canvas')
  content.append(canvas)
  return paginate(pdf.numPages, async number => {
    const page = await pdf.getPage(number)
    const { width, height } = page.getViewport({ scale: 1 })
    const target = Math.max(1200, content.clientWidth * devicePixelRatio)
    const scale = Math.min(target / width, Math.sqrt(6000000 / (width * height)), 8192 / Math.max(width, height))
    const viewport = page.getViewport({ scale })
    canvas.width = Math.ceil(viewport.width)
    canvas.height = Math.ceil(viewport.height)
    await page.render({ canvas, viewport }).promise
    page.cleanup()
  })
})
