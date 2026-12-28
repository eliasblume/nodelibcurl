#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Multi-platform images. Build on a native runner so the CPU matches the package.
case ${1:-} in
  glibc) image=node:26.15.1-bookworm-slim@sha256:91800df00693b328158b9ed5ed77eb28d63afdba500fed37789eed57dc17e214 ;;
  musl)  image=node:26.15.1-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 ;;
  *) echo "Usage: bash scripts/build-linux.sh {glibc|musl}" >&2; exit 2 ;;
esac
case $(uname -m) in
  x86_64) arch=x64 ;;
  aarch64) arch=arm64 ;;
  *) echo "Expected an x64 or arm64 Linux runner" >&2; exit 2 ;;
esac

builder="nodelibcurl-builder:$1-$arch"
docker build --build-arg "NODE_IMAGE=$image" --tag "$builder" scripts/linux
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/work" -w /work \
  "$builder" bash scripts/linux/build.sh

# Test without the compiler, system development libraries, or external network.
docker run --rm --network none -v "$PWD:/work:ro" -w /work \
  "$image" node scripts/linux/verify.cjs "$arch" "$1"
