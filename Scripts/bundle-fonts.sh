#!/usr/bin/env bash
set -euo pipefail
# Download only version-pinned upstream releases; package fonts only when the
# archive matches the recorded checksum and the license is included.
output=$1
mkdir -p "$output"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bundle() {
  local name=$1 url=$2 hash=$3 pattern=$4 license_url=$5
  local folder="$work/$name" archive="$work/$name.zip" license font
  mkdir -p "$folder"
  if ! curl --fail --location --silent --show-error --retry 2 --connect-timeout 15 --max-time 120 "$url" -o "$archive"; then return 1; fi
  if ! printf '%s  %s\n' "$hash" "$archive" | shasum -a 256 -c -; then return 1; fi
  if ! unzip -q "$archive" -d "$folder"; then return 1; fi
  font=$(find "$folder" -type f -name "$pattern" -print -quit)
  [[ -n "$font" ]] || return 1
  license=$(find "$folder" -type f \( -iname 'ofl.txt' -o -iname 'license' -o -iname 'license.txt' -o -iname 'licence.txt' \) -print -quit)
  if [[ -z "$license" ]]; then
    license="$folder/OFL.txt"
    curl --fail --location --silent --show-error --retry 2 --connect-timeout 15 --max-time 60 "$license_url" -o "$license" || return 1
  fi
  grep -qi 'SIL OPEN FONT LICENSE' "$license" || return 1
  cp "$font" "$output/" || return 1
  cp "$license" "$output/$name-LICENSE.txt" || return 1
}
bundle JetBrainsMono 'https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip' '6f6376c6ed2960ea8a963cd7387ec9d76e3f629125bc33d1fdcd7eb7012f7bbf' 'JetBrainsMono-Regular.ttf' 'https://raw.githubusercontent.com/JetBrains/JetBrainsMono/v2.304/OFL.txt' || echo '::warning::JetBrains Mono could not be bundled; installed fonts remain available.'
bundle FiraCode 'https://github.com/tonsky/FiraCode/releases/download/6.2/Fira_Code_v6.2.zip' '0949915ba8eb24d89fd93d10a7ff623f42830d7c5ffc3ecbf960e4ecad3e3e79' 'FiraCode-Regular.ttf' 'https://raw.githubusercontent.com/tonsky/FiraCode/6.2/LICENSE' || echo '::warning::Fira Code could not be bundled; installed fonts remain available.'
