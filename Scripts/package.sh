#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test -d dist/Portlane.app
rm -f dist/Portlane-Universal.zip dist/Portlane-Universal.dmg dist/SHA256SUMS.txt
# ditto preserves the macOS bundle and signature.
ditto -c -k --sequesterRsrc --keepParent dist/Portlane.app dist/Portlane-Universal.zip
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto dist/Portlane.app "$stage/Portlane.app"
ln -s /Applications "$stage/Applications"
hdiutil create -volname Portlane -srcfolder "$stage" -ov -format UDZO dist/Portlane-Universal.dmg
(cd dist && shasum -a 256 Portlane-Universal.zip Portlane-Universal.dmg > SHA256SUMS.txt)
