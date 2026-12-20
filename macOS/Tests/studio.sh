#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
d="$(cd "$1" && pwd -P)"
target="$d/StudioTest.app"
mkdir -p "$target/Contents/MacOS"
cp -X "$d/ffmpeg-8.0.1/ffmpeg" "$target/Contents/MacOS/"
ditto "$d/release/VERO 视频修复.app/Contents/Resources" "$target/Contents/Resources"
sed 's/com.liran6666667.vero.video.mac/com.liran6666667.vero.video.test/' macOS/Info.plist > "$target/Contents/Info.plist"
swiftc -O -target arm64-apple-macos13.3 -module-cache-path "$d/swift" macOS/Sources/{Restoration,Video,Studio,Style,Interface}.swift macOS/Tests/StudioTest.swift -o "$target/Contents/MacOS/VeroVideo"
codesign -f -s - "$target"
"$target/Contents/MacOS/VeroVideo" "$d"
