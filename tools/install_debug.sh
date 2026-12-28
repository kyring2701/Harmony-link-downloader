#!/usr/bin/env bash
# Install the built unsigned HAP to an already-running emulator/device.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEVECO="${DEVECO_STUDIO_HOME:-/Applications/DevEco-Studio.app/Contents}"
HDC="${HDC:-$DEVECO/sdk/default/openharmony/toolchains/hdc}"
HAP="$ROOT/entry/build/default/outputs/default/entry-default-unsigned.hap"

TARGET="${1:-${HDC_TARGET:-}}"
if [ -z "$TARGET" ]; then
  TARGET="$("$HDC" list targets 2>/dev/null | tr -d '\r' | grep -vE '^(\[Empty\]|$)|Offline' | head -1 || true)"
fi
if [ -z "$TARGET" ]; then
  echo "BLOCKED: no online hdc target; start the HarmonyOS emulator first" >&2
  exit 2
fi
if [ ! -f "$HAP" ]; then
  echo "MISSING: $HAP; run tools/build_quiet.sh first" >&2
  exit 2
fi
echo "target: $TARGET"
"$HDC" -t "$TARGET" install -r "$HAP" 2>&1 | tail -3
"$HDC" -t "$TARGET" shell aa start -b com.videodl.app.ohos -a EntryAbility 2>&1 | tail -2
