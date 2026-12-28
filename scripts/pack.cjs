'use strict'
const assert = require('node:assert/strict')
const { copyFileSync, mkdirSync, readdirSync, readFileSync, writeFileSync } = require('node:fs')
const { createHash } = require('node:crypto')
const { join } = require('node:path')
const build = require('../package.json')
const upstream = require('node-libcurl/package.json')
const root = 'node_modules/node-libcurl'
const dist = 'dist'
const targets = ['win32-x64', 'win32-arm64', 'linux-x64-glibc', 'linux-arm64-glibc', 'linux-x64-musl', 'linux-arm64-musl']

assert.equal(upstream.version, build.devDependencies['node-libcurl'])
assert.match(build.version, /^\d+\.\d+\.\d+-native\.\d+$/)
assert.equal(build.version.split('-')[0], upstream.version)
assert.deepEqual(readdirSync('artifacts').sort(), targets.slice().sort(), 'Expected one artifact per target')
mkdirSync(dist)
const integrity = {}
for (const target of targets) {
  const dir = join('artifacts', target)
  const bytes = readFileSync(join(dir, 'node_libcurl.node'))
  const arm = target.includes('-arm64')
  if (target.startsWith('win32-')) {
    assert.equal(bytes.toString('ascii', 0, 2), 'MZ')
    const pe = bytes.readUInt32LE(60)
    assert.equal(bytes.readUInt32LE(pe), 0x4550)
    assert.equal(bytes.readUInt16LE(pe + 4), arm ? 0xaa64 : 0x8664)
  } else {
    assert.equal(bytes.toString('hex', 0, 6), '7f454c460201')
    assert.equal(bytes.readUInt16LE(18), arm ? 183 : 62)
    assert.equal(bytes.includes('libc.musl-'), target.endsWith('-musl'))
  }
  const out = join(dist, 'prebuilds', target)
  mkdirSync(join(out, 'notices'), { recursive: true })
  writeFileSync(join(out, 'node_libcurl.node'), bytes)
  integrity[target] = createHash('sha256').update(bytes).digest('hex')
  const notices = ['curl', 'openssl', 'nghttp2', 'brotli', 'zlib', 'node-addon-api']
  if (target.startsWith('win32-')) notices.push('node-gyp')
  for (const name of notices) {
    const file = name + '.txt'
    const notice = readFileSync(join(dir, 'notices', file))
    assert.ok(notice.length > 50)
    writeFileSync(join(out, 'notices', file), notice)
  }
}
writeFileSync(join(dist, 'SHA256SUMS.json'), JSON.stringify(integrity, null, 2) + '\n')

// Keep upstream's public modules and declarations. Change only the native binding path.
let patched = 0
for (const file of readdirSync(join(root, 'dist'), { recursive: true, withFileTypes: true })) {
  if (!file.isFile() || !/\.(?:js|d\.ts)$/.test(file.name)) continue
  const path = join(file.parentPath, file.name)
  const out = join(dist, path.slice(root.length + 1))
  mkdirSync(require('node:path').dirname(out), { recursive: true })
  let source = readFileSync(path, 'utf8')
  source = source.replaceAll("require('../lib/binding/node_libcurl.node')", () => {
    patched++
    return "require('../binding.cjs')"
  })
  assert.ok(!source.includes('lib/binding/node_libcurl.node'))
  writeFileSync(out, source.replace(/^\/\/# sourceMappingURL=.*/gm, ''))
}
assert.equal(patched, 7, 'Review updated upstream loaders')
copyFileSync('scripts/binding.cjs', join(dist, 'binding.cjs'))
copyFileSync(join(root, 'LICENSE'), join(dist, 'LICENSE.node-libcurl'))
for (const name of ['LICENSE', 'README.md']) copyFileSync(name, join(dist, name))
const manifest = {
  name: '@eliasblume/nodelibcurl',
  version: build.version,
  description: 'Prebuilt node-libcurl for Node 26 on Windows and Linux (glibc and musl), x64 and arm64.',
  license: 'MIT',
  repository: { type: 'git', url: 'git+https://github.com/eliasblume/nodelibcurl.git' },
  main: upstream.main,
  types: upstream.types,
  engines: build.engines,
  os: ['linux', 'win32'],
  cpu: ['x64', 'arm64'],
  dependencies: { tslib: upstream.dependencies.tslib },
  publishConfig: { access: 'public', registry: 'https://registry.npmjs.org/' }
}
writeFileSync(join(dist, 'package.json'), JSON.stringify(manifest, null, 2) + '\n')
console.log(manifest.name, manifest.version, integrity)
