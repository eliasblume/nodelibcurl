'use strict'

const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')

const arch = process.argv[2]
const binary = readFileSync(require.resolve('node-libcurl/lib/binding/node_libcurl.node'))
assert.equal(process.platform, 'win32')
assert.equal(process.arch, arch)
assert.equal(binary.toString('ascii', 0, 2), 'MZ')
const pe = binary.readUInt32LE(0x3c)
assert.equal(binary.readUInt32LE(pe), 0x4550, 'Invalid PE signature')
assert.equal(binary.readUInt16LE(pe + 4), { arm64: 0xaa64, x64: 0x8664 }[arch], 'Unexpected PE machine')

const { Curl } = require('node-libcurl')
const info = Curl.getVersionInfo()
console.log(Curl.getVersionInfoString())
assert.equal(info.version, '8.24.0')
assert.match(info.sslVersion, /\bOpenSSL\/3\.5\.10\b/)
assert.match(Curl.getVersion(), /\bnghttp2\/1\.72\.0\b/)
assert.equal(info.brotliVersion, 'brotli/1.2.1')
assert.equal(info.libzVersion, '1.4')
for (const feature of ['SSL', 'HTTP2', 'brotli']) {
  assert.ok(info.features.includes(feature), `Missing libcurl feature ${feature}`)
}
assert.ok(info.protocols.includes('https'), 'Missing HTTPS support')
