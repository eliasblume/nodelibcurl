'use strict'

const assert = require('node:assert/strict')
const http2 = require('node:http2')
const { brotliCompressSync } = require('node:zlib')
const { Curl, CurlHttpVersion, curly } = require('node-libcurl')

const [arch, libc] = process.argv.slice(2)
assert.equal(process.versions.node, '26.15.1')
assert.equal(process.arch, arch)
assert.equal(process.report.getReport().header.glibcVersionRuntime ? 'glibc' : 'musl', libc)
assert.equal(require('node-libcurl/package.json').version, '5.2.0')
console.log(Curl.getVersionInfoString())
const info = Curl.getVersionInfo()
assert.equal(info.version, '8.24.0')
assert.equal(info.sslVersion, 'OpenSSL/3.5.10')
assert.equal(info.brotliVersion, 'brotli/1.2.1')
assert.equal(info.libzVersion, '1.4')
assert.ok(Curl.getVersion().split(' ').includes('nghttp2/1.72.0'))
for (const feature of ['HTTP2', 'SSL', 'brotli', 'libz']) {
  assert.ok(info.features.includes(feature), `Missing ${feature}`)
}
assert.ok(info.protocols.includes('https'))

// Exercise the bundled decoder and HTTP/2 stack together without internet access.
const server = http2.createServer()
server.on('stream', stream => {
  stream.respond({ ':status': 200, 'content-encoding': 'br' })
  stream.end(brotliCompressSync('ok'))
})
server.listen(0, '127.0.0.1', async () => {
  try {
    const response = await curly(`http://127.0.0.1:${server.address().port}/`, {
      httpVersion: CurlHttpVersion.V2PriorKnowledge,
      acceptEncoding: 'br',
      FORBID_REUSE: 1,
      timeoutMs: 5000,
    })
    assert.equal(response.statusCode, 200)
    assert.equal(response.data.toString(), 'ok')
  } finally {
    server.close()
  }
})
