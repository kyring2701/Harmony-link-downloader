#!/usr/bin/env bash
# Recreate the pinned HarmonyOS Go toolchain outside the repository.
# This is optional when OHOS_GOROOT already points to a matching toolchain.
set -euo pipefail

EXP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$EXP_DIR/../.." && pwd)"
BASE="${PAN_L6_BASE:-$REPO_ROOT/.build/go-feasibility}"
OHOS_GOROOT="${OHOS_GOROOT:-$BASE/toolchains/ohos-go-1.26.5}"
HOST_GOROOT="${HOST_GOROOT:-$REPO_ROOT/.build/toolchains/go-1.27.5}"
EXPECTED_COMMIT="19667c7abfc332f848b5bd1f293e4aeb0e9991a9"

if [ -x "$OHOS_GOROOT/bin/go" ] && [ -f "$OHOS_GOROOT/VERSION" ]; then
  echo "OHOS toolchain already present: $OHOS_GOROOT"
  exit 0
fi
if [ ! -x "$HOST_GOROOT/bin/go" ]; then
  echo "missing bootstrap Go: $HOST_GOROOT/bin/go (Go 1.27.5 expected)" >&2
  exit 1
fi

mkdir -p "$(dirname "$OHOS_GOROOT")" "$BASE/home"
if [ ! -d "$OHOS_GOROOT/.git" ]; then
  if [ -e "$OHOS_GOROOT" ]; then
    echo "refusing to overwrite non-empty path: $OHOS_GOROOT" >&2
    exit 1
  fi
  git clone --no-checkout https://github.com/star4277/ohos-go.git "$OHOS_GOROOT"
fi
git -C "$OHOS_GOROOT" fetch --depth=1 origin "$EXPECTED_COMMIT"
git -C "$OHOS_GOROOT" checkout --detach "$EXPECTED_COMMIT"
ACTUAL_COMMIT="$(git -C "$OHOS_GOROOT" rev-parse HEAD)"
if [ "$ACTUAL_COMMIT" != "$EXPECTED_COMMIT" ]; then
  echo "toolchain commit mismatch: $ACTUAL_COMMIT" >&2
  exit 1
fi

(
  cd "$OHOS_GOROOT/src"
  env -i \
    PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
    HOME="$BASE/home" \
    TMPDIR="${TMPDIR:-/tmp}" \
    GOROOT_BOOTSTRAP="$HOST_GOROOT" \
    ./make.bash
) > "$BASE/logs/pan-l6-toolchain-build.log" 2>&1 || {
  echo "toolchain build failed; see $BASE/logs/pan-l6-toolchain-build.log" >&2
  tail -n 25 "$BASE/logs/pan-l6-toolchain-build.log" >&2
  exit 1
}
echo "toolchain ready: $("$OHOS_GOROOT/bin/go" version), commit $EXPECTED_COMMIT"
