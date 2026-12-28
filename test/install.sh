#!/bin/sh
set -eu
target=$1
set -- package/eliasblume-nodelibcurl-*.tgz
test "$#" -eq 1
(cd package && sha256sum -c SHA256SUMS)
mkdir consumer
cp test/smoke.cjs consumer/
cp "$1" consumer/addon.tgz
cd consumer
printf '{"private":true,"name":"smoke","version":"0.0.0"}\n' > package.json
printf 'ignoreScripts: true\n' > pnpm-workspace.yaml
npm exec --yes --package pnpm@12.18.0 -- pnpm add ./addon.tgz
node smoke.cjs "$target"
