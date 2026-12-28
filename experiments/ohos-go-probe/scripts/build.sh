#!/usr/bin/env bash
set -euo pipefail

EXP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$EXP_DIR/../.." && pwd)"

DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
OHOS_GOROOT="${OHOS_GOROOT:-$REPO_ROOT/.build/go-feasibility/toolchains/ohos-go-1.26.5}"
SDK_DIR="$DEVECO_HOME/sdk/default/openharmony"
NDK_BIN="$SDK_DIR/native/llvm/bin"
GO_BIN="$OHOS_GOROOT/bin/go"
CC="$NDK_BIN/aarch64-unknown-linux-ohos-clang"
CXX="$NDK_BIN/aarch64-unknown-linux-ohos-clang++"
BASE="${PROBE_BUILD_DIR:-$REPO_ROOT/.build/go-feasibility}"
OUT_DIR="$BASE/out/fork"
LOG_DIR="$BASE/logs"

mkdir -p "$OUT_DIR" "$LOG_DIR" "$BASE/go-cache" "$BASE/gopath" "$BASE/gomodcache" "$BASE/home" \
  "$EXP_DIR/entry/libs/arm64-v8a"

for bin in "$GO_BIN" "$CC" "$CXX" "$DEVECO_HOME/tools/ohpm/bin/ohpm" \
  "$DEVECO_HOME/tools/hvigor/bin/hvigorw" "$DEVECO_HOME/tools/node/bin/node"; do
  if [ ! -x "$bin" ]; then
    echo "missing tool: $bin" >&2
    exit 1
  fi
done

for name in detect.go share.go; do
  if ! cmp -s "$REPO_ROOT/pan/internal/share/$name" \
    "$EXP_DIR/entry/src/main/cpp/go/share/$name"; then
    echo "original share source differs: $name (copied files must stay byte-identical)" >&2
    exit 1
  fi
done

(
  cd "$EXP_DIR/entry/src/main/cpp/go"
  env -i \
    PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
    HOME="$BASE/home" \
    TMPDIR="${TMPDIR:-/tmp}" \
    GOROOT="$OHOS_GOROOT" \
    GOTOOLCHAIN=local \
    GOCACHE="$BASE/go-cache" \
    GOPATH="$BASE/gopath" \
    GOMODCACHE="$BASE/gomodcache" \
    CGO_ENABLED=1 \
    GOOS=openharmony \
    GOARCH=arm64 \
    CC="$CC" \
    CXX="$CXX" \
    CGO_CFLAGS="-O2 -g -ftls-model=global-dynamic" \
    CGO_CXXFLAGS="-O2 -g -ftls-model=global-dynamic" \
    CGO_LDFLAGS="-Wl,-z,lazy" \
    "$GO_BIN" build -buildmode=c-shared -trimpath \
      -ldflags='-s -w -checklinkname=0 -linkmode external -extldflags "-Wl,-z,lazy"' \
      -o "$OUT_DIR/libgoohosprobe.so" .
) > "$LOG_DIR/go-probe-build.log" 2>&1 || {
  echo "Go build failed; tail follows (full log: $LOG_DIR/go-probe-build.log)" >&2
  tail -n 30 "$LOG_DIR/go-probe-build.log" >&2
  exit 1
}

cp "$OUT_DIR/libgoohosprobe.so" "$EXP_DIR/entry/libs/arm64-v8a/libgoohosprobe.so"

export DEVECO_SDK_HOME="$DEVECO_HOME/sdk"
export JAVA_HOME="$DEVECO_HOME/jbr/Contents/Home"
export PATH="$DEVECO_HOME/tools/node/bin:$JAVA_HOME/bin:/usr/bin:/bin:/usr/sbin:/sbin"

(
  cd "$EXP_DIR"
  "$DEVECO_HOME/tools/ohpm/bin/ohpm" install --all
  "$DEVECO_HOME/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default assembleHap
) > "$LOG_DIR/probe-hvigor-build.log" 2>&1 || {
  echo "HAP build failed; tail follows (full log: $LOG_DIR/probe-hvigor-build.log)" >&2
  tail -n 35 "$LOG_DIR/probe-hvigor-build.log" >&2
  exit 1
}

HAP="$EXP_DIR/entry/build/default/outputs/default/entry-default-unsigned.hap"
echo "BUILD_OK"
echo "Go library: $OUT_DIR/libgoohosprobe.so"
echo "HAP: $HAP"
