#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Builds the DocC documentation without a package plugin dependency.
#   Scripts/build-docc.sh [output-dir] [hosting-base-path]
# With a hosting base path, the output is a static website for GitHub Pages.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
output=${1:-"$root/.build/XLSX.doccarchive"}
base=${2:-}
cd "$root"
scratch="$root/.build/docc-build"
swift package --scratch-path "$scratch" dump-symbol-graph --skip-synthesized-members >/dev/null 2>&1
symbols=$(mktemp -d "${TMPDIR:-/tmp}/swift-xlsx-docc.XXXXXXXX")
trap 'rm -rf "$symbols"' EXIT HUP INT TERM
symbol=$(find "$scratch" -type f -name XLSX.symbols.json -print -quit)
test -n "$symbol"
cp "$symbol" "$symbols/XLSX.symbols.json"
set -- convert Sources/XLSX/XLSX.docc --additional-symbol-graph-dir "$symbols" \
  --fallback-display-name XLSX --fallback-bundle-identifier io.github.thorfuchs.swift-xlsx \
  --fallback-bundle-version 0.1.0 --output-path "$output" --warnings-as-errors
if [ -n "$base" ]; then
  # Symbol pages link to their declaration on GitHub.
  source="https://github.com/ThorFuchs/Swift-XLSX/blob/$(git rev-parse HEAD)"
  set -- "$@" --transform-for-static-hosting --hosting-base-path "$base" \
    --source-service github --source-service-base-url "$source" --checkout-path "$root"
fi
if command -v docc >/dev/null 2>&1; then docc "$@"; else xcrun docc "$@"; fi
printf 'Documentation: %s\n' "$output"
