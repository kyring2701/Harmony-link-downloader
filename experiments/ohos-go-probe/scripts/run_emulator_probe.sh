#!/usr/bin/env bash
set -euo pipefail

EXP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HDC="${HDC:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc}"
TARGET="${HDC_TARGET:-127.0.0.1:5555}"
BUNDLE="com.example.goohosverify"
ABILITY="EntryAbility"
HAP="$EXP_DIR/entry/build/default/outputs/default/entry-default-unsigned.hap"

if [ ! -f "$HAP" ]; then
  echo "missing HAP; run scripts/build.sh first: $HAP" >&2
  exit 1
fi
if ! "$HDC" list targets | grep -Fxq "$TARGET"; then
  echo "target not connected: $TARGET" >&2
  exit 2
fi

"$HDC" -t "$TARGET" install -r "$HAP"
"$HDC" -t "$TARGET" shell hilog -r >/dev/null 2>&1 || true
"$HDC" -t "$TARGET" shell aa start -a "$ABILITY" -b "$BUNDLE"

line=""
for _ in $(seq 1 25); do
  sleep 1
  line="$("$HDC" -t "$TARGET" shell "hilog -x | grep -F 'PROBE_OUTPUT=' | tail -n 1" 2>/dev/null | tr -d '\r' || true)"
  if [ -n "$line" ]; then
    break
  fi
done

if [ -z "$line" ]; then
  echo "no PROBE_OUTPUT log found" >&2
  exit 1
fi
echo "$line"
if ! printf '%s\n' "$line" | grep -Fq "PROBE_RESULT=PASS"; then
  echo "probe did not pass" >&2
  exit 1
fi
echo "DEVICE_PROBE_PASS"
