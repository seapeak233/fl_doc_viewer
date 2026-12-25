import { notices } from './notices.mjs'
import { build } from 'esbuild'
import { gzipSync } from 'node:zlib'
import { copyFileSync, mkdirSync, readdirSync, writeFileSync, rmSync } from 'node:fs'

const packages = new Set()
const out = '../assets'
mkdirSync(out, { recursive: true })
copyFileSync('src/shell.html', out + '/shell.html')
for (const name of ['markdown', 'docx', 'pptx', 'excel', 'pdf', 'doc', 'ppt', 'office']) {
  const result = await build({
    entryPoints: ['src/' + name + '.js'],
    bundle: true, minify: true, target: ['chrome100', 'safari16'],
    format: 'iife', write: false, metafile: true, legalComments: 'inline',
    ...(name === 'office' && {
      inject: ['src/browser-globals.js'],
      alias: { crypto: './src/browser-crypto.js', stream: 'stream-browserify', timers: 'timers-browserify' }
    }),
    define: { 'import.meta.url': '"about:blank"' }
  })
  const file = result.outputFiles[0]
  const data = gzipSync(file.contents, { level: 9 })
  writeFileSync(out + '/' + name + '.js.gz', data)
  console.log(name, Math.ceil(data.length / 1024) + ' KiB')
  for (const path of Object.keys(Object.values(result.metafile.outputs)[0].inputs)) {
    if (path.startsWith('node_modules/')) {
      const parts = path.split('/')
      const start = parts.lastIndexOf('node_modules') + 1
      packages.add(parts.slice(1, start + (parts[start].startsWith('@') ? 2 : 1)).join('/'))
    }
  }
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
