#!/usr/bin/env bash
# Minimal local build helper for link-downloader HarmonyOS MVP.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEVECO="/Applications/DevEco-Studio.app/Contents"
export DEVECO_SDK_HOME="$DEVECO/sdk"
export JAVA_HOME="$DEVECO/jbr/Contents/Home"
export PATH="$DEVECO/tools/node/bin:$JAVA_HOME/bin:$PATH"

"$DEVECO/tools/ohpm/bin/ohpm" install >/dev/null
BUILD_LOG="$(mktemp -t linkdown_hvigor)"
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
    >/dev/null
  echo "OK: entry/build/default/outputs/default/entry-default-unsigned.hap"
elif grep -q 'BUILD SUCCESSFUL' "$BUILD_LOG"; then
  echo "OK: entry/build/default/outputs/default/entry-default-unsigned.hap"
else
  tail -40 "$BUILD_LOG"
  exit 1
fi
