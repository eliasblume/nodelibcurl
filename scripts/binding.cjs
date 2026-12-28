'use strict'

// Upstream initializes the native callbacks in dist/moduleSetup.js before loading this file.
const { arch, platform, versions } = process
if (versions.modules !== '147' || versions.node.split('.')[0] !== '26') {
  throw new Error('@eliasblume/nodelibcurl requires Node.js 26 (ABI 147). Got ' + process.version)
}

const libc = platform === 'linux'
  ? (process.report.getReport().header.glibcVersionRuntime ? '-glibc' : '-musl')
  : ''
const target = platform + '-' + arch + libc
if (!['linux', 'win32'].includes(platform) || !['x64', 'arm64'].includes(arch)) {
  throw new Error('@eliasblume/nodelibcurl has no binary for ' + target)
}
module.exports = require('./prebuilds/' + target + '/node_libcurl.node')
