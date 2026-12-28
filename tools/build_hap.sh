#!/usr/bin/env bash
# Minimal local build helper for link-downloader HarmonyOS MVP.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEVECO="/Applications/DevEco-Studio.app/Contents"
export DEVECO_SDK_HOME="$DEVECO/sdk"
export JAVA_HOME="$DEVECO/jbr/Contents/Home"
export PATH="$DEVECO/tools/node/bin:$JAVA_HOME/bin:$PATH"

LOG_DIR="$ROOT/.build/logs"
mkdir -p "$LOG_DIR"
ZIP="$ROOT/entry/src/main/resources/rawfile/python312.zip"
NEED_REPACK=0
if [ ! -f "$ZIP" ] || [ ! -f "$ROOT/entry/src/main/ets/generated/PythonRev.ets" ]; then
  NEED_REPACK=1
elif ! cmp -s <(unzip -p "$ZIP" lib/python3.12/site-packages/bridge.py 2>/dev/null) "$ROOT/python/bridge.py"; then
  NEED_REPACK=1
fi
if [ "$NEED_REPACK" = "1" ]; then
  "$ROOT/tools/repack_python_zip.sh" >>"$LOG_DIR/python-repack.log" 2>&1
fi

if ! "$DEVECO/tools/ohpm/bin/ohpm" install >"$LOG_DIR/ohpm.log" 2>&1; then
  echo "FAILED: ohpm install (see .build/logs/ohpm.log)"
  tail -15 "$LOG_DIR/ohpm.log"
  exit 1
fi
BUILD_LOG="$LOG_DIR/hvigor-latest.log"
set +e
"$DEVECO/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default assembleHap >"$BUILD_LOG" 2>&1
set -e

if grep -q 'Failed :entry:default@PackageHap' "$BUILD_LOG" && \
   ! grep -qE 'Failed :entry:default@(CompileArkTS|BuildNativeWithNinja|BuildNativeWithCmake|CompileResource|ProcessLibs)' "$BUILD_LOG"; then
  # hvigor's worker picks /usr/bin/java; invoke the same packing step with DevEco's JBR directly.
  "$JAVA_HOME/bin/java" -Dfile.encoding=utf-8 -jar \
    "$DEVECO/sdk/default/openharmony/toolchains/lib/app_packing_tool.jar" \
    --mode hap --force true \
    --lib-path "$ROOT/entry/build/default/intermediates/stripped_native_libs/default" \
    --json-path "$ROOT/entry/build/default/intermediates/package/default/module.json" \
    --resources-path "$ROOT/entry/build/default/intermediates/res/default/resources" \
    --index-path "$ROOT/entry/build/default/intermediates/res/default/resources.index" \
    --pack-info-path "$ROOT/entry/build/default/outputs/default/pack.info" \
    --out-path "$ROOT/entry/build/default/outputs/default/entry-default-unsigned.hap" \
    --ets-path "$ROOT/entry/build/default/intermediates/loader_out/default/ets" \
    --pkg-context-path "$ROOT/entry/build/default/intermediates/loader/default/pkgContextInfo.json" \
    >>"$BUILD_LOG" 2>&1
  echo "OK: entry/build/default/outputs/default/entry-default-unsigned.hap"
elif grep -q 'BUILD SUCCESSFUL' "$BUILD_LOG"; then
  echo "OK: entry/build/default/outputs/default/entry-default-unsigned.hap"
else
  echo "FAILED: see $BUILD_LOG"
  tail -40 "$BUILD_LOG"
  exit 1
fi
