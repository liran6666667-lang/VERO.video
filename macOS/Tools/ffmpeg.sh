#!/bin/bash
set -euo pipefail
cd "$1"
archive=ffmpeg-8.0.1.tar.xz
if [[ ! -f "$archive" ]]; then
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 -o "$archive" "https://ffmpeg.org/releases/$archive"
fi
echo "05ee0b03119b45c0bdb4df654b96802e909e0a752f72e4fe3794f487229e5a41  $archive" | shasum -a 256 -c -
tar -xf "$archive"
cd ffmpeg-8.0.1
export MACOSX_DEPLOYMENT_TARGET=13.3
./configure --disable-autodetect --disable-network --disable-everything --disable-doc --disable-debug \
  --disable-ffprobe --disable-ffplay --disable-avdevice --enable-ffmpeg --enable-protocol=file \
  --enable-demuxer=matroska,avi --enable-muxer=mov --enable-parser=h264,hevc,mpeg4video,aac,mpegaudio,ac3,opus,vorbis,flac \
  --enable-decoder=h264,hevc,mpeg4,aac,mp3,ac3,eac3,opus,vorbis,flac,pcm_s16le,pcm_s24le,pcm_f32le \
  --enable-encoder=pcm_s16le --enable-filter=aresample,format,scale --enable-bsf=aac_adtstoasc,extract_extradata
make -j4 ffmpeg
./ffmpeg -version
