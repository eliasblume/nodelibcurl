'use strict'
const { copyFileSync, mkdirSync } = require('node:fs')
const { strictEqual } = require('node:assert')
const [target] = process.argv.slice(2)
strictEqual(target.split('-')[0], process.platform)
strictEqual(target.split('-')[1], process.arch)
strictEqual(process.versions.modules, '147')
mkdirSync('artifacts', { recursive: true })
copyFileSync('node_modules/node-libcurl/lib/binding/node_libcurl.node', 'artifacts/node_libcurl.node')
