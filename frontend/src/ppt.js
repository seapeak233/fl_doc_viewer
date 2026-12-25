import { createSlideViewer } from '@file-viewer/ppt'
import { content, install, paginate, requestPassword } from './viewer.js'

install(async bytes => {
  const parseOptions = {}
  const viewer = createSlideViewer(content, { worker: false, parseOptions })
  for (;;) {
    try {
      const model = await viewer.load(bytes)
      return paginate(model.slides.length, page => viewer.goTo(page - 1))
    } catch (error) {
      if (!['ENCRYPTED_PPT', 'PASSWORD_INVALID'].includes(error.code)) throw error
      parseOptions.password = await requestPassword(error.code === 'PASSWORD_INVALID')
    } finally {
      // 已加载的幻灯片无需保留打开密码。
      if (viewer.value) delete parseOptions.password
    }
  }
})
