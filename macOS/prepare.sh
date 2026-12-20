#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p "$1/weights"
d="$(cd "$1" && pwd -P)"
if [[ ! -x "$d/venv/bin/python" ]]; then uv venv --python 3.12 "$d/venv"; fi
uv pip install --python "$d/venv/bin/python" torch==2.7.0 coremltools==9.0 numpy==1.26.4 dmgbuild==1.6.5
weights=https://github.com/xinntao/Real-ESRGAN/releases/download
for path in v0.2.1/RealESRGAN_x2plus.pth v0.2.5.0/realesr-general-x4v3.pth; do
    file="$d/weights/$(basename "$path")"
    if [[ ! -f "$file" ]]; then
        curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 "$weights/$path" -o "$file.part"
        mv "$file.part" "$file"
    fi
done
"$d/venv/bin/python" macOS/Tools/convert.py "$d"
swiftc -module-cache-path "$d/swift" macOS/Tools/Compile.swift -o "$d/compile"
"$d/compile" "$d"
bash macOS/Tools/ffmpeg.sh "$d"
