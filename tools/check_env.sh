#!/usr/bin/env bash
# Verify the local HarmonyOS toolchain. Read-only; never prints large logs.
set -uo pipefail

DEVECO="${DEVECO_STUDIO_HOME:-/Applications/DevEco-Studio.app/Contents}"
missing=0

check_path() {
  if [ -e "$DEVECO/$1" ]; then
    printf 'OK   %s\n' "$2"
  else
    printf 'MISS %s (%s)\n' "$2" "$DEVECO/$1"
    missing=1
  fi
}

check_path sdk/default/openharmony/ets "HarmonyOS SDK (ets)"
check_path sdk/default/openharmony/native "HarmonyOS NDK"
check_path sdk/default/openharmony/native/llvm/bin/clang "NDK clang"
check_path sdk/default/openharmony/toolchains/hdc "hdc"
check_path sdk/default/openharmony/toolchains/lib/app_packing_tool.jar "HAP packer"
check_path tools/hvigor/bin/hvigorw "hvigorw"
check_path tools/ohpm/bin/ohpm "ohpm"
check_path tools/node/bin/node "Bundled Node.js"
check_path jbr/Contents/Home/bin/java "DevEco JBR"

for tool in python3 unzip zip cmp; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf 'OK   %s\n' "$tool"
  else
    printf 'MISS %s\n' "$tool"
    missing=1
  fi
done

if command -v go >/dev/null 2>&1; then
  printf 'INFO go: %s\n' "$(go version)"
else
  echo "WARN go: not installed on host (pan-engine survey pending)"
fi

HDC="$DEVECO/sdk/default/openharmony/toolchains/hdc"
if [ -x "$HDC" ]; then
  online="$("$HDC" list targets 2>/dev/null | tr -d '\r' | grep -vE '^(\[Empty\]|$)|Offline' || true)"
  if [ -n "$online" ]; then
    printf 'INFO hdc online: %s\n' "$(echo "$online" | tr '\n' ' ')"
  else
    echo "INFO hdc: no online target (emulator not running)"
  fi
fi

if [ "$missing" -ne 0 ]; then
  echo "ENV CHECK FAILED"
  exit 1
fi
echo "ENV CHECK OK"
