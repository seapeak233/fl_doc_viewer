import { decrypt, isEncrypted } from 'officecrypto-tool'

// 仅对 OLE 容器加载，PPT 使用自己的密码接口。成功后只在内存中交给渲染器。
window.openOfficeBytes = async (bytes, requestPassword) => {
  if (!isEncrypted(bytes)) return bytes
  let retry = false
  for (;;) {
    const password = await requestPassword(retry)
    try {
      return new Uint8Array(await decrypt(bytes, { password }))
    } catch (error) {
      if (error.message !== 'The password is incorrect') throw new Error('无法读取此加密文档')
      retry = true
    }
  }
}
