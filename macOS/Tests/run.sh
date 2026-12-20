#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
d="$(cd "$1" && pwd -P)"
ffmpeg -v error -f lavfi -i testsrc2=size=384x240:rate=12 -f lavfi -i sine=frequency=440 \
    -f lavfi -i sine=frequency=880 -map 0:v -map 1:a -map 2:a -t 3 -c:v libx264 -pix_fmt yuv420p \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:a aac -y "$d/彩色视频.mp4"
for ext in mkv avi; do
    ffmpeg -v error -i "$d/彩色视频.mp4" -map 0 -c copy -y "$d/demo.$ext"
done
swiftc -O -module-cache-path "$d/swift" macOS/Sources/{Restoration,Video}.swift macOS/Tests/Pipeline.swift -o "$d/test"
ffmpeg -v error -f lavfi -i testsrc2=size=1920x1080:rate=30000/1001 -frames:v 3 -c:v libx264 -pix_fmt yuv420p -y "$d/full.mp4"
ffmpeg -v error -f lavfi -i testsrc2=size=270x480:rate=25 -f lavfi -i sine=frequency=1500 -t 0.16 \
    -c:v libx264 -pix_fmt yuv420p -c:a pcm_s16le -y "$d/portrait.mov"
ffmpeg -v error -display_rotation:v:0 90 -i "$d/彩色视频.mp4" -c copy -y "$d/rotated.mp4"
ffmpeg -v error -i "$d/彩色视频.mp4" -vf "select='not(eq(n,12))'" -fps_mode vfr -c:v libx264 -an -y "$d/vfr.mp4"
for file in rotated.mp4 vfr.mp4; do
    if "$d/test" "$d" "$d/$file"; then echo "Expected rejection: $file"; exit 1; fi
done
"$d/test" "$d" "$d/full.mp4" light 4k mp4 100 0
"$d/test" "$d" "$d/full.mp4" standard 4k mov 100 0
"$d/test" "$d" "$d/portrait.mov" standard 2k mov 75 10
"$d/test" "$d" "$d/彩色视频.mp4" light original mp4 95 10
"$d/test" "$d" "$d/彩色视频.mp4" standard 1080p mov 100 0 0.5
bash macOS/Tests/studio.sh "$d"
for file in "$d"/*_VERO_* "$d"/Preview-*; do
    ffprobe -v error -show_entries stream=codec_name,duration,width,height,nb_frames,avg_frame_rate -of compact "$file"
done
