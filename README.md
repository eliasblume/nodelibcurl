# @eliasblume/nodelibcurl

Prebuilt [node-libcurl](https://github.com/JCMais/node-libcurl) 5.2.0 for Node.js 26 (ABI 147). One npm archive includes six targets and the upstream JavaScript API and TypeScript declarations. Installation needs no compiler, external binary downloads or lifecycle scripts.

```sh
pnpm add -E @eliasblume/nodelibcurl
```

```js
const { Curl, curly } = require('@eliasblume/nodelibcurl')
console.log(Curl.getVersionInfoString())
curly.get('https://example.com/', { timeoutMs: 5000 }).then(({ statusCode }) => console.log(statusCode))
```

For an existing project that imports `node-libcurl`, use an npm alias.

```sh
pnpm add -E node-libcurl@npm:@eliasblume/nodelibcurl
```

| Platform | x64 | ARM64 |
| --- | --- | --- |
| Windows | Windows Server 2022 | Windows 11 |
| Linux glibc | Debian 12 | Debian 12 |
| Linux musl | Alpine 3.24 | Alpine 3.24 |

These are the environments tested by CI. Linux requires the platform C and C++ runtimes. HTTPS needs a trusted root certificate store. The binaries include curl 8.24.0, OpenSSL, nghttp2, zlib and Brotli. [curl 8.24.0 removed NTLM support](https://curl.se/ch/8.24.0.html). Check the protocols and features in `Curl.getVersionInfo()` before upgrading applications that need other optional protocols.

## Releases

Each platform builds from the locked npm source and pinned native dependencies. The release workflow checks that the npm archive came from a successful build of the same commit, then publishes that archive with provenance. The GitHub release includes the archive and its SHA-256 digest. `SHA256SUMS.json` in the package lists individual binary digests.

This is an independent distribution. The upstream MIT license is in `LICENSE.node-libcurl` in the package. Each folder under `prebuilds/` includes the notices for its linked dependencies.
