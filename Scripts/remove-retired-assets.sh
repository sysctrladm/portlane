#!/usr/bin/env bash
# Overlay ZIPs cannot remove files from an existing checkout. Only remove the
# exact retired paths; never touch application support or user preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
files=(Resources/AppIcon.png Resources/AppIcon.svg Resources/GraphitePro.png Resources/SilverMint.png Sources/PortlaneCore/CodiconOutlines.swift Scripts/generate-codicon-outlines.py)
case "${1:-}" in
  --check)
    for path in "${files[@]}"; do
      if [[ -e "$path" || -L "$path" ]]; then
        echo "Retired asset remains: $path. Run bash Scripts/remove-retired-assets.sh before committing." >&2
        exit 1
      fi
    done ;;
  '') rm -f -- "${files[@]}" ;;
  *) echo 'Usage: bash Scripts/remove-retired-assets.sh [--check]' >&2; exit 2 ;;
esac
