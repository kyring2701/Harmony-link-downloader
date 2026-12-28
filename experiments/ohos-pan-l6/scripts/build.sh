#!/usr/bin/env bash
# Reproducibly build the original pan-engine as libpanengine.so with the pinned
# star4277/ohos-go toolchain, then assemble the isolated L6 probe HAP.
set -euo pipefail

EXP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$EXP_DIR/../.." && pwd)"

DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
OHOS_GOROOT="${OHOS_GOROOT:-$REPO_ROOT/.build/go-feasibility/toolchains/ohos-go-1.26.5}"
HOST_GOROOT="${HOST_GOROOT:-$REPO_ROOT/.build/toolchains/go-1.27.5}"
EXPECTED_OHOS_COMMIT="19667c7abfc332f848b5bd1f293e4aeb0e9991a9"
EXPECTED_OHOS_VERSION="go1.26.5"
SDK_DIR="$DEVECO_HOME/sdk/default/openharmony"
NDK_BIN="$SDK_DIR/native/llvm/bin"
GO_BIN="$OHOS_GOROOT/bin/go"
HOST_GO="$HOST_GOROOT/bin/go"
CC="$NDK_BIN/aarch64-unknown-linux-ohos-clang"
CXX="$NDK_BIN/aarch64-unknown-linux-ohos-clang++"
BASE="${PAN_L6_BASE:-$REPO_ROOT/.build/go-feasibility}"
PAN_BUILD="$BASE/pan-vendor/pan"
OUT_DIR="$BASE/out"
LOG_DIR="$BASE/logs"
UPSTREAM_PAN="$REPO_ROOT/pan"
OVERRIDE_FILE="$BASE/ohos-go1.26.5-vendor-overrides.txt"

mkdir -p "$OUT_DIR" "$LOG_DIR" "$BASE/go-cache" "$BASE/gopath" "$BASE/gomodcache" \
  "$BASE/host-gocache" "$BASE/host-gopath" "$BASE/home" "$BASE/home-go127" \
  "$EXP_DIR/entry/libs/arm64-v8a"

for bin in "$GO_BIN" "$HOST_GO" "$CC" "$CXX" "$DEVECO_HOME/tools/ohpm/bin/ohpm" \
  "$DEVECO_HOME/tools/hvigor/bin/hvigorw" "$DEVECO_HOME/tools/node/bin/node"; do
  if [ ! -x "$bin" ]; then
    echo "missing tool: $bin" >&2
    exit 1
  fi
done

# Pin the toolchain version and source revision; never touch the global Go.
OHOS_VERSION="$(env -i PATH="/usr/bin:/bin:/usr/sbin:/sbin" HOME="$BASE/home" \
  GOROOT="$OHOS_GOROOT" GOTOOLCHAIN=local "$GO_BIN" env GOVERSION)"
if [ "$OHOS_VERSION" != "$EXPECTED_OHOS_VERSION" ]; then
  echo "unexpected OHOS Go version: $OHOS_VERSION (want $EXPECTED_OHOS_VERSION)" >&2
  exit 1
fi
OHOS_COMMIT="$(git -C "$OHOS_GOROOT" rev-parse HEAD 2>/dev/null || true)"
if [ -n "$OHOS_COMMIT" ] && [ "$OHOS_COMMIT" != "$EXPECTED_OHOS_COMMIT" ]; then
  echo "unexpected OHOS Go commit: $OHOS_COMMIT" >&2
  exit 1
fi
HOST_VERSION="$(env -i PATH="/usr/bin:/bin:/usr/sbin:/sbin" HOME="$BASE/home-go127" \
  GOROOT="$HOST_GOROOT" GOTOOLCHAIN=local "$HOST_GO" env GOVERSION)"
if [ "$HOST_VERSION" != "go1.27.5" ]; then
  echo "unexpected bootstrap/host Go version: $HOST_VERSION" >&2
  exit 1
fi
echo "OHOS Go: $OHOS_VERSION (star4277/ohos-go @ ${OHOS_COMMIT:-$EXPECTED_OHOS_COMMIT})"
echo "Host Go: $HOST_VERSION"

# Build only in an isolated copy. The upstream pan/ tree is never modified.
# rsync includes pan/cmd/pan-engine/ohos_export.go from this repository.
rsync -a --delete --exclude '.build/' "$UPSTREAM_PAN/" "$PAN_BUILD/"

# Generate vendor/ with host Go 1.27.5, then lower only the copied module's
# go directive and dependency metadata so the pinned Go 1.26.5 accepts them.
: > "$OVERRIDE_FILE"
(
  cd "$PAN_BUILD"
  env -i \
    PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
    HOME="$BASE/home-go127" \
    TMPDIR="${TMPDIR:-/tmp}" \
    GOROOT="$HOST_GOROOT" \
    GOTOOLCHAIN=local \
    GOCACHE="$BASE/host-gocache" \
    GOPATH="$BASE/host-gopath" \
    GOMODCACHE="$BASE/gomodcache" \
    "$HOST_GO" mod vendor
) > "$LOG_DIR/pan-l6-vendor-generate.log" 2>&1 || {
  echo "go mod vendor failed; see $LOG_DIR/pan-l6-vendor-generate.log" >&2
  tail -n 25 "$LOG_DIR/pan-l6-vendor-generate.log" >&2
  exit 1
}

python3 - "$PAN_BUILD/go.mod" "$PAN_BUILD/vendor/modules.txt" "$OVERRIDE_FILE" <<'PY'
import re, sys
go_mod, modules_txt, report = sys.argv[1:]
lines = open(go_mod, encoding="utf-8").read().splitlines(keepends=True)
for i, line in enumerate(lines):
    m = re.fullmatch(r"go (\d+)\.(\d+)(?:\.(\d+))?\s*\n?", line)
    if m and (int(m.group(1)), int(m.group(2)), int(m.group(3) or 0)) > (1, 26, 0):
        lines[i] = "go 1.26.0\n"
        break
open(go_mod, "w", encoding="utf-8").writelines(lines)

out = []
changed = 0
pat = re.compile(r"^## explicit; go (\d+)\.(\d+)(?:\.(\d+))?\s*$")
for line in open(modules_txt, encoding="utf-8"):
    m = pat.match(line.rstrip("\n"))
    if m and (int(m.group(1)), int(m.group(2)), int(m.group(3) or 0)) > (1, 26, 5):
        out.append("## explicit; go 1.26.0\n")
        changed += 1
    else:
        out.append(line)
open(modules_txt, "w", encoding="utf-8").writelines(out)
open(report, "w", encoding="utf-8").write(
    "go.mod go directive lowered to 1.26.0\n"
    f"vendor/modules.txt explicit;go entries lowered to 1.26.0: {changed}\n"
)
print(f"vendor metadata lowered in isolated copy; explicit entries changed={changed}")
PY

# Build the unmodified original command/server/queue/engine in c-shared mode.
# ohos_export.go is our only added Go file: it reuses main's command dispatch
# and replaces stdin/stdout with an in-process interface for NAPI.
(
  cd "$PAN_BUILD"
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
    "$GO_BIN" build -mod=vendor -tags ohosnapi -buildmode=c-shared -trimpath \
      -ldflags='-s -w -checklinkname=0 -linkmode external -extldflags "-Wl,-z,lazy"' \
      -o "$OUT_DIR/libpanengine.so" ./cmd/pan-engine
) > "$LOG_DIR/pan-l6-ohos-build.log" 2>&1 || {
  echo "pan shared-library build failed; see $LOG_DIR/pan-l6-ohos-build.log" >&2
  tail -n 35 "$LOG_DIR/pan-l6-ohos-build.log" >&2
  exit 1
}

cp "$OUT_DIR/libpanengine.so" "$EXP_DIR/entry/libs/arm64-v8a/libpanengine.so"

export DEVECO_SDK_HOME="$DEVECO_HOME/sdk"
export JAVA_HOME="$DEVECO_HOME/jbr/Contents/Home"
export PATH="$DEVECO_HOME/tools/node/bin:$JAVA_HOME/bin:/usr/bin:/bin:/usr/sbin:/sbin"
(
  cd "$EXP_DIR"
  "$DEVECO_HOME/tools/ohpm/bin/ohpm" install --all
  "$DEVECO_HOME/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default assembleHap
) > "$LOG_DIR/pan-l6-hvigor-build.log" 2>&1 || {
  echo "HAP build failed; see $LOG_DIR/pan-l6-hvigor-build.log" >&2
  tail -n 40 "$LOG_DIR/pan-l6-hvigor-build.log" >&2
  exit 1
}

HAP="$EXP_DIR/entry/build/default/outputs/default/entry-default-unsigned.hap"
echo "BUILD_OK"
echo "pan shared library: $OUT_DIR/libpanengine.so"
echo "HAP: $HAP"
unzip -l "$HAP" | grep -E 'libs/arm64-v8a/lib(panengine|panl6napi)\.so' || true
