'use strict'
const assert = require('node:assert/strict')
const http2 = require('node:http2')
const { createHash } = require('node:crypto')
const { readFileSync } = require('node:fs')
const { join, dirname } = require('node:path')
const { brotliCompressSync } = require('node:zlib')
const name = '@eliasblume/nodelibcurl'
const { Curl, CurlHttpVersion, curly } = require(name)
const pkg = require(name + '/package.json')
const dir = dirname(require.resolve(name + '/package.json'))
const index = require(name + '/SHA256SUMS.json')
const target = process.argv[2]
assert.equal(pkg.name, name)
assert.equal(pkg.scripts, undefined)
assert.deepEqual(Object.keys(pkg.dependencies), ['tslib'])
assert.equal(process.versions.modules, '147')
assert.equal(Object.keys(index).length, 6)
for (const [platform, expected] of Object.entries(index)) {
  const file = join(dir, 'prebuilds', platform, 'node_libcurl.node')
  assert.equal(createHash('sha256').update(readFileSync(file)).digest('hex'), expected)
  assert.equal(Boolean(require.cache[file]), platform === target)
}
assert.ok(index[target], target)
const info = Curl.getVersionInfo()
console.log(target, pkg.version, Curl.getVersionInfoString())
assert.equal(info.version, '8.24.0')
assert.match(info.sslVersion, /OpenSSL\/3\.5\.10\b/)
for (const key of ['HTTP2', 'SSL', 'brotli']) assert.ok(info.features.includes(key))
assert.ok(info.protocols.includes('https'))

const server = http2.createServer()
let connections = 0
server.on('session', () => connections++)
server.on('stream', stream => {
  stream.respond({ ':status': 200, 'content-encoding': 'br' })
  stream.end(brotliCompressSync('transfer verified'))
})
server.listen(0, '127.0.0.1', async () => {
  try {
    const url = 'http://127.0.0.1:' + server.address().port + '/'
    for (const close of [0, 1]) {
      const result = await curly.get(url, {
        httpVersion: CurlHttpVersion.V2PriorKnowledge,
        acceptEncoding: 'br', proxy: '', timeoutMs: 5000, FORBID_REUSE: close,
      })
      assert.equal(result.statusCode, 200)
      assert.equal(result.data.toString(), 'transfer verified')
    }
    assert.equal(connections, 1)
    assert.equal((await import(name)).Curl, Curl)
  } finally {
    server.close()
  }
})
