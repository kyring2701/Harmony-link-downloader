#!/usr/bin/env bash
# Minimal smoke test: offline packaging checks, then device launch if an
# emulator/device is online. Exit 2 means "device unavailable", not a bug.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEVECO="${DEVECO_STUDIO_HOME:-/Applications/DevEco-Studio.app/Contents}"
HDC="${HDC:-$DEVECO/sdk/default/openharmony/toolchains/hdc}"

echo "== offline checks =="
python3 tools/check_parity.py | tail -20 || exit 1
ZIP=entry/src/main/resources/rawfile/python312.zip
if unzip -tq "$ZIP" >/dev/null; then
  echo "OK   runtime zip integrity"
else
  echo "FAIL runtime zip integrity"
  exit 1
fi
rev="$(sed -n "s/.*'\(py-[0-9a-f]*\)'.*/\1/p" entry/src/main/ets/generated/PythonRev.ets)"
if command -v sha256sum >/dev/null 2>&1; then
  want="py-$(sha256sum "$ZIP" | cut -c1-12)"
else
  want="py-$(shasum -a 256 "$ZIP" | cut -c1-12)"
fi
if [ -n "$rev" ] && [ "$rev" = "$want" ]; then
  echo "OK   PY_REV matches zip ($rev)"
else
  echo "FAIL PY_REV=$rev zip=$want"
  exit 1
fi

TARGET="${1:-${HDC_TARGET:-}}"
if [ -z "$TARGET" ]; then
  TARGET="$("$HDC" list targets 2>/dev/null | tr -d '\r' | grep -vE '^(\[Empty\]|$)|Offline' | head -1 || true)"
fi
if [ -z "$TARGET" ]; then
  echo "DEVICE UNAVAILABLE: offline checks passed; no online hdc target to launch on"
  exit 2
fi
echo "== device smoke ($TARGET) =="
"$HDC" -t "$TARGET" shell aa start -b com.videodl.app.ohos -a EntryAbility >/dev/null 2>&1 || {
  echo "FAIL aa start EntryAbility"; exit 1;
}
sleep 3
pid="$("$HDC" -t "$TARGET" shell pidof com.videodl.app.ohos 2>/dev/null | tr -d '\r\n ' || true)"
if [ -z "$pid" ]; then
  echo "FAIL com.videodl.app.ohos is not running after launch"
  exit 1
fi
echo "OK   com.videodl.app.ohos pid=$pid"
if "$HDC" -t "$TARGET" shell uitest dumpLayout -p /data/local/tmp/linkdown_layout.json >/dev/null 2>&1; then
  "$HDC" -t "$TARGET" file recv /data/local/tmp/linkdown_layout.json .build/layout.json >/dev/null 2>&1 || true
  if [ -f .build/layout.json ] && grep -q '链接\|解析\|设置' .build/layout.json; then
    echo "OK   ArkUI layout contains expected text"
  else
    echo "WARN ArkUI layout missing expected text; inspect .build/layout.json"
  fi
else
  echo "WARN uitest dumpLayout unavailable; process smoke only"
fi
echo "SMOKE OK (process; full feature checks still require scenario tests)"
