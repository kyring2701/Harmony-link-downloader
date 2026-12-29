#!/usr/bin/env bash
# Build the original pan-engine shared library for the formal entry module.
# Reuses the verified L6 OHOS Go toolchain, isolated vendor copy and lazy TLS
# link flags. Unchanged sources are skipped (ArkUI-only edits never rebuild Go).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
BASE="${PAN_L6_BASE:-$ROOT/.build/go-feasibility}"
OHOS_GOROOT="${OHOS_GOROOT:-$BASE/toolchains/ohos-go-1.26.5}"
HOST_GOROOT="${HOST_GOROOT:-$ROOT/.build/toolchains/go-1.27.5}"
OHOS_GOROOT="$OHOS_GOROOT" HOST_GOROOT="$HOST_GOROOT" \
SDK_DIR="$DEVECO_HOME/sdk/default/openharmony"
NDK_BIN="$SDK_DIR/native/llvm/bin"
GO_BIN="$OHOS_GOROOT/bin/go"
HOST_GO="$HOST_GOROOT/bin/go"
CC="$NDK_BIN/aarch64-unknown-linux-ohos-clang"
CXX="$NDK_BIN/aarch64-unknown-linux-ohos-clang++"
PAN_BUILD="$BASE/pan-vendor/pan"
OUT_DIR="$BASE/out"
LOG_DIR="$BASE/logs"
MANIFEST="$ROOT/entry/libs/arm64-v8a/libpanengine.sha256"
TARGET="$ROOT/entry/libs/arm64-v8a/libpanengine.so"
CACHE_TOOL="$ROOT/tools/pan_build_cache.py"
PYTHON_BIN="${PYTHON:-python3}"
for bin in "$GO_BIN" "$HOST_GO" "$CC" "$CXX"; do
  [ -x "$bin" ] || { echo "missing tool: $bin" >&2; exit 1; }
done
"$PYTHON_BIN" "$CACHE_TOOL" guard-go --root "$ROOT" || {
  echo "go compatibility guard rejected this build (see docs/UPSTREAM.md)" >&2
  exit 1
}
OHOS_GO_VERSION="$("$GO_BIN" version | awk '{print $3}')"
HOST_GO_VERSION="$("$HOST_GO" version | awk '{print $3}')"
CACHE_KEY="$("$PYTHON_BIN" "$CACHE_TOOL" key --root "$ROOT" \
  --ohos-go-version "$OHOS_GO_VERSION" --host-go-version "$HOST_GO_VERSION")" || {
  echo "failed to compute Go build cache key" >&2
  exit 1
}
if "$PYTHON_BIN" "$CACHE_TOOL" check --root "$ROOT" --key "$CACHE_KEY" \
    --target "$TARGET" --manifest "$MANIFEST" >/dev/null 2>&1; then
  echo "PAN_ENGINE_REUSE $TARGET"
  exit 0
fi
mkdir -p "$OUT_DIR" "$LOG_DIR" "$BASE/go-cache" "$BASE/gopath" "$BASE/gomodcache" \
  "$BASE/host-gocache" "$BASE/host-gopath" "$BASE/home" "$BASE/home-go127" \
  "$(dirname "$TARGET")"
rsync -a --delete --exclude '.build/' "$ROOT/pan/" "$PAN_BUILD/"
(
  cd "$PAN_BUILD"
  env -i PATH="/usr/bin:/bin:/usr/sbin:/sbin" HOME="$BASE/home-go127" TMPDIR="${TMPDIR:-/tmp}" \
    GOROOT="$HOST_GOROOT" GOTOOLCHAIN=local GOCACHE="$BASE/host-gocache" \
    GOPATH="$BASE/host-gopath" GOMODCACHE="$BASE/gomodcache" "$HOST_GO" mod vendor
) > "$LOG_DIR/pan-formal-vendor.log" 2>&1
python3 - "$PAN_BUILD/go.mod" "$PAN_BUILD/vendor/modules.txt" <<'PY'
import re, sys
go_mod, modules_txt = sys.argv[1:]
lines = open(go_mod, encoding="utf-8").read().splitlines(keepends=True)
for i, line in enumerate(lines):
    m = re.fullmatch(r"go (\d+)\.(\d+)(?:\.(\d+))?\s*\n?", line)
    if m and (int(m.group(1)), int(m.group(2)), int(m.group(3) or 0)) > (1, 26, 0):
        lines[i] = "go 1.26.0\n"
        break
open(go_mod, "w", encoding="utf-8").writelines(lines)
out = []
pat = re.compile(r"^## explicit; go (\d+)\.(\d+)(?:\.(\d+))?\s*$")
for line in open(modules_txt, encoding="utf-8"):
    m = pat.match(line.rstrip("\n"))
    if m and (int(m.group(1)), int(m.group(2)), int(m.group(3) or 0)) > (1, 26, 5):
        out.append("## explicit; go 1.26.0\n")
    else:
        out.append(line)
open(modules_txt, "w", encoding="utf-8").writelines(out)
PY
(
  cd "$PAN_BUILD"
  env -i PATH="/usr/bin:/bin:/usr/sbin:/sbin" HOME="$BASE/home" TMPDIR="${TMPDIR:-/tmp}" \
    GOROOT="$OHOS_GOROOT" GOTOOLCHAIN=local GOCACHE="$BASE/go-cache" \
    GOPATH="$BASE/gopath" GOMODCACHE="$BASE/gomodcache" \
    CGO_ENABLED=1 GOOS=openharmony GOARCH=arm64 CC="$CC" CXX="$CXX" \
    CGO_CFLAGS="-O2 -g -ftls-model=global-dynamic" CGO_CXXFLAGS="-O2 -g -ftls-model=global-dynamic" \
    CGO_LDFLAGS="-Wl,-z,lazy" \
    "$GO_BIN" build -mod=vendor -tags ohosnapi -buildmode=c-shared -trimpath \
      -ldflags='-s -w -checklinkname=0 -linkmode external -extldflags "-Wl,-z,lazy"' \
      -o "$OUT_DIR/libpanengine.so" ./cmd/pan-engine
) > "$LOG_DIR/pan-formal-ohos-build.log" 2>&1 || {
  echo "pan shared-library build failed; see $LOG_DIR/pan-formal-ohos-build.log" >&2
  tail -n 25 "$LOG_DIR/pan-formal-ohos-build.log" >&2
  exit 1
}
cp "$OUT_DIR/libpanengine.so" "$TARGET.tmp.$$"
mv -f "$TARGET.tmp.$$" "$TARGET"
CACHE_KEY="$("$PYTHON_BIN" "$CACHE_TOOL" key --root "$ROOT" \
  --ohos-go-version "$OHOS_GO_VERSION" --host-go-version "$HOST_GO_VERSION")"
"$PYTHON_BIN" "$CACHE_TOOL" write-manifest --key "$CACHE_KEY" --target "$TARGET" \
  --manifest "$MANIFEST" --ohos-go-version "$OHOS_GO_VERSION" \
  --host-go-version "$HOST_GO_VERSION" >/dev/null
printf 'pan_engine_version: %s\npan_engine_cache_key: %s\n' "$("$GO_BIN" version)" "$CACHE_KEY" > "$BASE/out/libpanengine.meta.txt"
echo "PAN_ENGINE_BUILT $TARGET $(wc -c <"$TARGET" | tr -d ' ') bytes cache_key=$CACHE_KEY"
