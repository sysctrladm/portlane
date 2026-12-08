#!/usr/bin/env bash
# Build-time only: acquire the exact original Lucide assets from the official npm package.
set -euo pipefail
cd "$(dirname "$0")/.."
version=0.468.0
cache="$PWD/.build/lucide-inputs"
mkdir -p "$cache"
archive="$cache/lucide-static-$version.tgz"
if [[ ! -s "$archive" ]]; then
  command -v npm >/dev/null || { echo 'npm (Node.js) is required to fetch the pinned Lucide build assets.' >&2; exit 1; }
  # npm validates registry integrity; lifecycle scripts are explicitly disabled.
  npm pack "lucide-static@$version" --ignore-scripts --registry=https://registry.npmjs.org --pack-destination "$cache" --silent
fi
test -s "$archive"
if [[ ! -x "$cache/venv/bin/python" ]]; then python3 -m venv "$cache/venv"; fi
"$cache/venv/bin/python" -m pip --disable-pip-version-check install --only-binary=:all: 'fonttools==4.63.0'
"$cache/venv/bin/python" Scripts/test-lucide-generator.py
"$cache/venv/bin/python" Scripts/generate-lucide-artwork.py "$archive" --license "$cache/InterfaceIcons-LICENSE.txt"
