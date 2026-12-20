#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export COPYFILE_DISABLE=1
[[ "$(uname -m)" = arm64 ]]
mkdir -p "$1"
d="$(cd "$1" && pwd -P)"
app="$d/release/VERO 视频修复.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"
build_swift() {
    swiftc -module-cache-path "$d/swift" -target arm64-apple-macos13.3 "$@"
}
if [[ ! -d "$d/Models/standard.mlmodelc" || ! -d "$d/Models/light.mlmodelc" ]]; then
    build_swift macOS/Tools/Compile.swift -o "$d/compile"
    "$d/compile" "$d"
fi
if [[ -f "$d/standard.reference" ]]; then
    build_swift -O macOS/Sources/Restoration.swift macOS/Tests/Numerics.swift -o "$d/check"
    "$d/check" "$d"
fi
unzip -p VERO_1.0_Source.zip '*/src/VeroVideo.App/Assets/vero-logo.png' > "$d/logo.png"
build_swift macOS/Tools/Icon.swift -o "$d/icon"
"$d/icon" "$d/VERO.iconset" "$d/logo.png"
iconutil -c icns "$d/VERO.iconset" -o "$d/VERO.icns"
cp -X "$d/VERO.icns" "$d/logo.png" "$resources/"
if [[ ! -x "$d/ffmpeg-8.0.1/ffmpeg" ]]; then bash macOS/Tools/ffmpeg.sh "$d"; fi
cp -X "$d/ffmpeg-8.0.1/ffmpeg" "$app/Contents/MacOS/ffmpeg"
codesign -f -s - --timestamp=none "$app/Contents/MacOS/ffmpeg"
cp -X macOS/Info.plist "$app/Contents/"
ditto --norsrc --noextattr "$d/Models" "$resources/Models"
{
    cat LICENSE
    printf '\n\nReal-ESRGAN x2plus and general-x4v3 (Core ML)\nhttps://github.com/xinntao/Real-ESRGAN\n\n'
    unzip -p VERO_1.0_Source.zip '*/Dependencies/licenses/real-esrgan/LICENSE.txt'
    echo "FFmpeg 8.0.1 · LGPL 2.1+ · https://ffmpeg.org/releases/ffmpeg-8.0.1.tar.xz"
    echo "Source and build scripts: https://github.com/liran6666667-lang/VERO.video"
    cat "$d/ffmpeg-8.0.1/LICENSE.md" "$d/ffmpeg-8.0.1/COPYING.LGPLv2.1"
} > "$resources/Licenses.txt"
build_swift -O -whole-module-optimization macOS/Sources/*.swift -o "$app/Contents/MacOS/VeroVideo"
codesign -f -s - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
file "$app/Contents/MacOS/VeroVideo"
