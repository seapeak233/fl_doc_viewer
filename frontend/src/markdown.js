import { content, install } from './viewer.js'
import { processOnce } from './worker.js'

install(async bytes => {
  content.className = 'article'
  content.innerHTML = await processOnce(bytes)
})
