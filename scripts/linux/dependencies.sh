#!/usr/bin/env bash
set -euo pipefail
jobs=$(nproc)
mkdir -p "$PREFIX/notices"

fetch() {
  local name=$1 sha=$2 url=$3 license=$4
  curl -fsSL --retry 4 --connect-timeout 20 --max-time 180 "$url" -o "$name.tar.gz"
  echo "$sha  $name.tar.gz" | sha256sum -c -
  mkdir "$name"
  tar -xzf "$name.tar.gz" --strip-components=1 -C "$name"
  cp "$name/$license" "$PREFIX/notices/${name%-*}.txt"
}

fetch openssl-3.5.10 809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03 \
  https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz LICENSE.txt
fetch zlib-1.4 02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584 \
  https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz LICENSE
fetch brotli-1.2.1 98d35d11a78dc453aebb7d10c3748f3f73ff78c8267c0dc697b8631f67bf7e8f \
  https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.2.1 LICENSE
fetch nghttp2-1.72.0 443b05d6cae9ffe934257d350c6fb93a68d0a082503f09030a08f4b32d798dcd \
  https://github.com/nghttp2/nghttp2/releases/download/v1.72.0/nghttp2-1.72.0.tar.gz COPYING
fetch curl-8.24.0 879678355aba249bff88332d297dae28c606dbd435720faa52d166c2abf15ef4 \
  https://curl.se/download/curl-8.24.0.tar.gz COPYING

(
  cd openssl-3.5.10
  ./Configure --prefix="$PREFIX" --libdir=lib --openssldir=/etc/ssl -fPIC \
    no-shared no-pinshared no-module no-apps no-tests no-docs
  make -s -j"$jobs" install_dev
)

build_static() {
  local source=$1
  shift
  cmake -S "$source" -B "$source/build" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_PREFIX_PATH="$PREFIX" \
    -DBUILD_SHARED_LIBS=OFF "$@"
  cmake --build "$source/build" --parallel "$jobs" --target install
}

build_static zlib-1.4 -DZLIB_BUILD_SHARED=OFF -DZLIB_BUILD_TESTING=OFF
build_static brotli-1.2.1 -DBROTLI_BUILD_TOOLS=OFF
build_static nghttp2-1.72.0 -DENABLE_LIB_ONLY=ON -DBUILD_STATIC_LIBS=ON \
  -DENABLE_DOC=OFF -DBUILD_TESTING=OFF
build_static curl-8.24.0 -DBUILD_CURL_EXE=OFF -DBUILD_TESTING=OFF -DBUILD_EXAMPLES=OFF \
  -DBUILD_LIBCURL_DOCS=OFF -DBUILD_MISC_DOCS=OFF -DCURL_USE_PKGCONFIG=OFF \
  -DCURL_USE_OPENSSL=ON -DOPENSSL_USE_STATIC_LIBS=ON -DOPENSSL_ROOT_DIR="$PREFIX" \
  -DCURL_ZLIB=ON -DZLIB_USE_STATIC_LIBS=ON -DCURL_BROTLI=ON -DBROTLI_USE_STATIC_LIBS=ON \
  -DUSE_NGHTTP2=ON -DNGHTTP2_USE_STATIC_LIBS=ON -DCURL_ZSTD=OFF \
  -DCURL_USE_LIBPSL=OFF -DCURL_USE_LIBSSH2=OFF -DUSE_LIBIDN2=OFF -DCURL_DISABLE_LDAP=ON \
  -DCURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt -DCURL_CA_PATH=none
"$PREFIX/bin/curl-config" --static-libs
