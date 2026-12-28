#!/usr/bin/env bash
set -euo pipefail
npm ci --ignore-scripts --include=dev --no-audit --no-fund
mkdir -p artifacts/notices
cp "$PREFIX"/notices/*.txt artifacts/notices/
cp node_modules/node-addon-api/LICENSE.md artifacts/notices/node-addon-api.txt

cd node_modules/node-libcurl
# Keep the bundled static archives local to the addon. Node exports some of
# the same OpenSSL, nghttp2, zlib and Brotli symbols.
export LDFLAGS="-L$PREFIX/lib -Wl,--exclude-libs,ALL -Wl,-z,now"
node ../node-gyp/bin/node-gyp.js rebuild --nodedir=/usr/local --jobs="$(nproc)" -- \
  -Dmodule_name=node_libcurl -Dmodule_path="$PWD/lib/binding" \
  -Dcurl_static_build=true -Dcurl_config_bin="$PREFIX/bin/curl-config"

addon=lib/binding/node_libcurl.node
strip --strip-unneeded "$addon"
needed=$(readelf -d "$addon" | sed -n 's/.*(NEEDED).*\[\(.*\)\].*/\1/p')
echo "Dynamic dependencies:"
echo "$needed"
while read -r lib; do
  case $lib in
    libc.so.6|libc.musl-*.so.1|libm.so.6|libgcc_s.so.1|libstdc++.so.6|libpthread.so.0|libdl.so.2|librt.so.1|ld-linux-*.so.*) ;;
    *) echo "Unexpected dependency: $lib" >&2; exit 1 ;;
  esac
done <<< "$needed"
