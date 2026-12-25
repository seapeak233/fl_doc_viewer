import { notices } from './notices.mjs'
import { build } from 'esbuild'
import { gzipSync } from 'node:zlib'
import { copyFileSync, mkdirSync, readdirSync, writeFileSync, rmSync } from 'node:fs'

const packages = new Set()
const out = '../assets'
mkdirSync(out, { recursive: true })
copyFileSync('src/shell.html', out + '/shell.html')
async function bundle(name) {
  const result = await build({
    entryPoints: ['src/' + name + '.js'],
    bundle: true, minify: true, target: ['chrome100', 'safari16'],
    format: 'iife', write: false, metafile: true, legalComments: 'inline',
    ...(name === 'office-worker' && {
      inject: ['src/browser-globals.js'],
      alias: { crypto: './src/browser-crypto.js', stream: 'stream-browserify', timers: 'timers-browserify' }
    }),
    define: { 'import.meta.url': '"about:blank"' }
  })
  for (const path of Object.keys(Object.values(result.metafile.outputs)[0].inputs)) {
    if (path.startsWith('node_modules/')) {
      const parts = path.split('/')
      const start = parts.lastIndexOf('node_modules') + 1
      packages.add(parts.slice(1, start + (parts[start].startsWith('@') ? 2 : 1)).join('/'))
    }
  }
  return result.outputFiles[0].text
}

for (const name of ['markdown', 'docx', 'pptx', 'excel', 'pdf', 'doc', 'ppt', 'office']) {
  let source = await bundle(name)
  if (['pdf', 'excel', 'office', 'doc', 'markdown'].includes(name)) {
    // Worker 脚本和入口一起分发。保留函数形式，禁用 Worker 时可在原页面运行。
    const worker = await bundle(name + '-worker')
    source = '(() => { function runWorker(){\n' + worker + '\n}\n' + source + '\n})()'
  }
  const data = gzipSync(source, { level: 9 })
  writeFileSync(out + '/' + name + '.js.gz', data)
  console.log(name, Math.ceil(data.length / 1024) + ' KiB')
}
const pdf = 'node_modules/pdfjs-dist/'
rmSync(out + '/pdf', { recursive: true, force: true })
mkdirSync(out + '/pdf')
for (const dir of ['cmaps', 'standard_fonts', 'wasm']) {
  for (const file of readdirSync(pdf + dir)) {
    if (/\.(bcmap|ttf|pfb|wasm)$/.test(file) && !/^(quickjs|qcms)/.test(file)) {
      copyFileSync(pdf + dir + '/' + file, out + '/pdf/' + file)
    }
  }
}
notices(packages)
