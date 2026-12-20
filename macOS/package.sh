#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
d="$(cd "$1" && pwd -P)"
mkdir -p dist
name=VERO-Video-1.0-Mac-Apple-Silicon.dmg
codesign --verify --strict --deep "$d/release/VERO 视频修复.app"
swiftc -module-cache-path "$d/swift" macOS/Tools/Disk.swift -o "$d/disk"
"$d/disk" "$d"
"$d/venv/bin/dmgbuild" -s macOS/Tools/disk.py -D root="$d" "VERO 视频修复 1.0" "$d/$name"
hdiutil verify "$d/$name"
cp -X "$d/$name" dist/
cd dist
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
