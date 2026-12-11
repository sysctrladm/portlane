#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo 'Packaging must run on macOS.' >&2; exit 1; }
python3 Scripts/check-stability.py --toolchain
test -d dist/Portlane.app
[[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' dist/Portlane.app/Contents/Info.plist) == ir.rootprompt.portlane ]]
root=$PWD
rm -f dist/Portlane-Universal.zip dist/Portlane-Universal.dmg dist/SHA256SUMS.txt
work=$(mktemp -d)
mount_dir="$work/mount"
mounted=0
detach_image() {
  local attempt
  for attempt in 1 2 3 4 5; do
    if hdiutil detach "$mount_dir"; then
      mounted=0
      return 0
    fi
    sleep 2
  done
  return 1
}
cleanup() {
  if [[ $mounted == 1 ]]; then
    if ! hdiutil detach "$mount_dir" && ! hdiutil detach "$mount_dir" -force; then
      echo "Unable to detach $mount_dir; leaving temporary files intact." >&2
      return
    fi
  fi
  rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$work/stage" "$mount_dir"
# Build-only dependencies in an isolated environment; no app/runtime dependencies.
python3 -m venv "$work/venv"
py="$work/venv/bin/python"
"$py" -m pip --isolated install --disable-pip-version-check --require-hashes --only-binary=:all: -r Scripts/dmg-requirements.txt
# Preserve the app bundle and existing ad-hoc signature.
ditto dist/Portlane.app "$work/stage/Portlane.app"
ln -s /Applications "$work/stage/Applications"
# Finder uses a multi-resolution TIFF for the heading, instructions, arrow and footer.
# App and Applications icons and their labels are real Finder items, not background art.
"$py" Scripts/dmg-layout.py check-assets Resources/DMG
tiffutil -cathidpicheck Resources/DMG/background.png Resources/DMG/background@2x.png -out "$work/stage/.background.tiff"
hdiutil create -volname Portlane -fs HFS+ -srcfolder "$work/stage" -format UDRW -ov "$work/writable.dmg"
hdiutil attach "$work/writable.dmg" -nobrowse -noautoopen -owners off -mountpoint "$mount_dir"
mounted=1
# Keep Finder metadata outside the signed application bundle.
# SetFile -a E adds com.apple.FinderInfo and breaks strict signature verification.
"$py" Scripts/dmg-layout.py write "$mount_dir"
# Fail before compression if staging or layout generation modified the signed app.
codesign --verify --strict --verbose=2 "$mount_dir/Portlane.app"
# Do not use bless --openfolder: unsupported on current Apple Silicon/macOS.
sync
detach_image
hdiutil convert "$work/writable.dmg" -format UDZO -ov -o "$work/Portlane-Universal.dmg"
hdiutil verify "$work/Portlane-Universal.dmg"
# Re-mount the final compressed image to verify the published contents, not just staging.
mkdir -p "$mount_dir"
hdiutil attach "$work/Portlane-Universal.dmg" -readonly -nobrowse -noautoopen -owners off -mountpoint "$mount_dir"
mounted=1
"$py" Scripts/dmg-layout.py verify "$mount_dir"
[[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$mount_dir/Portlane.app/Contents/Info.plist") == ir.rootprompt.portlane ]]
codesign --verify --strict --verbose=2 "$mount_dir/Portlane.app"
lipo "$mount_dir/Portlane.app/Contents/MacOS/Portlane" -verify_arch arm64 x86_64
detach_image
mv "$work/Portlane-Universal.dmg" "$root/dist/Portlane-Universal.dmg"
shasum -a 256 dist/Portlane-Universal.dmg
