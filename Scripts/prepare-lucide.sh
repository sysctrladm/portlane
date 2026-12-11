#!/usr/bin/env bash
# Build-time only: install trusted vendored vectors, or convert the pinned official npm package.
set -euo pipefail
cd "$(dirname "$0")/.."
version=0.468.0
cache="$PWD/.build/lucide-inputs"
mkdir -p "$cache"
python3 Scripts/test-lucide-vendor.py
# A trusted, committed vendor export needs only Python's standard library.
# If present but inconsistent, fail closed instead of silently downloading.
if [[ -d Vendor/Lucide && "${PORTLANE_LUCIDE_REFRESH:-0}" != 1 ]]; then
  python3 Scripts/lucide-vendor.py install Vendor/Lucide
  exit 0
fi
archive="$cache/lucide-static-$version.tgz"
if [[ ! -s "$archive" ]]; then
  command -v npm >/dev/null || { echo 'npm (Node.js) is required to fetch the pinned Lucide build assets.' >&2; exit 1; }
  # npm validates registry integrity; lifecycle scripts are explicitly disabled.
  npm pack "lucide-static@$version" --ignore-scripts --registry=https://registry.npmjs.org --pack-destination "$cache" --silent
fi
test -s "$archive"
# Do not trust a cached environment solely because its version string matches.
# Recreate it from the official, hash-locked universal wheel each time.
rm -rf "$cache/venv"
python3 -m venv "$cache/venv"
"$cache/venv/bin/python" -m pip --isolated install --disable-pip-version-check --require-hashes --only-binary=:all: --no-deps -r Scripts/lucide-requirements.txt
"$cache/venv/bin/python" Scripts/test-lucide-generator.py
"$cache/venv/bin/python" Scripts/generate-lucide-artwork.py "$archive" --license "$cache/InterfaceIcons-LICENSE.txt"
