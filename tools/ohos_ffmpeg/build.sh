#!/usr/bin/env bash
# Build a minimal LGPL FFmpeg 7.1.1 static library set for HarmonyOS ARM64 (OHOS NDK)
# and the libffmpegcore.so JNI-free NAPI wrapper. No GPL / nonfree components.
# Usage: tools/ohos_ffmpeg/build.sh <ffmpeg-7.1.1.tar.xz> <DevEco sdk root> <work dir>
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TAR=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
SDK=${2:-/Applications/DevEco-Studio.app/Contents/sdk}
OUT=${3:-$(pwd)/.build/ffmpeg-ohos}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
NATIVE="$SDK/default/openharmony/native"
TC="$NATIVE/llvm/bin"
SYSROOT="$NATIVE/sysroot"
PREFIX="$OUT/install"
LAME_PREFIX="${LAME_PREFIX:-$OUT/lame-install}"
WORK="$OUT/work"
mkdir -p "$OUT" "$PREFIX"
if [ ! -d "$WORK/ffmpeg-7.1.1" ]; then
  rm -rf "$WORK"; mkdir -p "$WORK"
  tar -xf "$TAR" -C "$WORK"
fi
cd "$WORK/ffmpeg-7.1.1"
CC="$TC/aarch64-unknown-linux-ohos-clang"
CONFIG=(
  --target-os=linux --arch=aarch64 --cpu=armv8-a --enable-cross-compile
  --cc="$CC" --cxx="$TC/aarch64-unknown-linux-ohos-clang++"
  --ar="$TC/llvm-ar" --nm="$TC/llvm-nm" --ranlib="$TC/llvm-ranlib" --strip="$TC/llvm-strip"
  --sysroot="$SYSROOT" --prefix="$PREFIX"
  --disable-shared --enable-static --enable-pic --enable-small --disable-debug --disable-doc
  --disable-autodetect --disable-network --disable-everything
  --disable-programs --disable-avdevice --disable-avfilter --disable-postproc
  --disable-asm --disable-x86asm
  --enable-avformat --enable-avcodec --enable-avutil --enable-swresample
  --enable-protocol=file,pipe
  --enable-demuxer=mov,matroska,mpegts,mp3,aac,flac,ogg,wav,flv,h264,hevc,concat
  --enable-muxer=mp4,mov,ipod,matroska,webm,mp3,adts,flac,ogg,opus,wav,mpegts
  --enable-parser=h264,hevc,aac,aac_latm,mpegaudio,ac3,opus,vorbis,flac,vp9,av1,mpeg4video
  --enable-decoder=aac,aac_latm,mp3,ac3,eac3,opus,vorbis,flac,h264,hevc,vp9,mpeg4,pcm_s16le,pcm_s24le,pcm_s32le,pcm_f32le
  --enable-libmp3lame --enable-encoder=aac,flac,pcm_s16le,pcm_s24le,libmp3lame
  --extra-cflags="-I$LAME_PREFIX/include" --extra-ldflags="-L$LAME_PREFIX/lib"
  --enable-bsf=aac_adtstoasc,h264_mp4toannexb,hevc_mp4toannexb,extract_extradata,vp9_superframe,vp9_superframe_split,av1_frame_merge
)
if [ ! -f ffbuild/config.mak ] || [ "${FORCE_CONFIGURE:-0}" = 1 ]; then
  ./configure "${CONFIG[@]}" > "$OUT/configure.log" 2>&1 || { tail -30 "$OUT/configure.log"; exit 1; }
fi
make -j"$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" > "$OUT/make.log" 2>&1 || { tail -40 "$OUT/make.log"; exit 1; }
make install > "$OUT/install.log" 2>&1 || { tail -30 "$OUT/install.log"; exit 1; }
"$CC" --target=aarch64-linux-ohos --sysroot="$SYSROOT" -O2 -fPIC -shared \
  -I"$PREFIX/include" -I"$NATIVE/sysroot/usr/include" \
  "$ROOT/tools/ohos_ffmpeg/ffmpegwrap.c" \
  -Wl,--start-group \
  "$PREFIX/lib/libavformat.a" "$PREFIX/lib/libavcodec.a" "$PREFIX/lib/libswresample.a" "$PREFIX/lib/libavutil.a" "$LAME_PREFIX/lib/libmp3lame.a" \
  -Wl,--end-group -lm -Wl,-z,max-page-size=16384 -Wl,-soname,libffmpegcore.so \
  -o "$ROOT/entry/src/main/cpp/libs/arm64-v8a/libffmpegcore.so" 2> "$OUT/link.log" || { tail -30 "$OUT/link.log"; exit 1; }
"$TC/llvm-strip" "$ROOT/entry/src/main/cpp/libs/arm64-v8a/libffmpegcore.so"
{
  echo "FFmpeg $(cat RELEASE 2>/dev/null || cat VERSION)"
  echo "source sha256: $(shasum -a 256 "$TAR" | cut -d' ' -f1)"
  echo "license: LGPL-2.1-or-later (no --enable-gpl, no --enable-nonfree); LAME 3.100 LGPL-2.0-or-later static for libmp3lame" 
  echo "LAME source sha256: $(shasum -a 256 "$OUT/lame.tar.gz" | cut -d' ' -f1)"
  echo "config: ${CONFIG[*]}"
  echo "libffmpegcore.so: $(stat -f %z "$ROOT/entry/src/main/cpp/libs/arm64-v8a/libffmpegcore.so" 2>/dev/null || stat -c %s "$ROOT/entry/src/main/cpp/libs/arm64-v8a/libffmpegcore.so") bytes"
} > "$OUT/build-info.txt"
cat "$OUT/build-info.txt" | head -3
