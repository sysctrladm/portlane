#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo 'This build must run on macOS.' >&2; exit 1; }
python3 Scripts/check-stability.py --toolchain
bash Scripts/remove-retired-assets.sh --check
bash Scripts/prepare-lucide.sh
mkdir -p dist
# Independent architecture builds avoid requiring an Intel runner.
for arch in arm64 x86_64; do
  swift build --force-resolved-versions -c release --product Portlane --arch "$arch" --scratch-path ".build/$arch"
  bin_dir=$(swift build --force-resolved-versions -c release --product Portlane --arch "$arch" --scratch-path ".build/$arch" --show-bin-path)
  test -x "$bin_dir/Portlane"
  cp "$bin_dir/Portlane" "dist/Portlane-$arch.bin"
done
app=dist/Portlane.app
rm -rf "$app" dist/AppIcon.iconset
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist/AppIcon.iconset
lipo -create dist/Portlane-arm64.bin dist/Portlane-x86_64.bin -output "$app/Contents/MacOS/Portlane"
lipo "$app/Contents/MacOS/Portlane" -verify_arch arm64 x86_64
cp Resources/Info.plist "$app/Contents/Info.plist"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Resources/Onyx.png --out "dist/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size*2))
  sips -z "$double" "$double" Resources/Onyx.png --out "dist/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns dist/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp Resources/Onyx.png Resources/OnyxLight.png "$app/Contents/Resources/"
license=$(find .build -path '*/checkouts/SwiftTerm/LICENSE*' -type f -print -quit)
if [[ -z "$license" ]]; then license=$(find .build -ipath '*/checkouts/swiftterm/license*' -type f -print -quit); fi
if [[ -z "$license" ]]; then echo 'SwiftTerm license not found; aborting distribution.' >&2; exit 1; fi
cp "$license" "$app/Contents/Resources/SwiftTerm-LICENSE.txt"
cp .build/lucide-inputs/InterfaceIcons-LICENSE.txt "$app/Contents/Resources/InterfaceIcons-LICENSE.txt"
bash Scripts/bundle-fonts.sh "$app/Contents/Resources/Fonts"
plutil -lint "$app/Contents/Info.plist"
[[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist") == ir.rootprompt.portlane ]]
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
file "$app/Contents/MacOS/Portlane"
