import { parseMsDoc, renderMsDoc } from '@file-viewer/doc'
import { handle } from './worker-handler.js'

handle(({ bytes }) => renderMsDoc(parseMsDoc(bytes.buffer)))
