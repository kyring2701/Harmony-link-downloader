#!/usr/bin/env bash
# Quiet wrapper around build_hap.sh: full output goes to .build/logs, the
# caller only sees the artifact path or the first actionable errors.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
LOG_DIR="$ROOT/.build/logs"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/build-quiet-latest.log"

if "$ROOT/tools/build_hap.sh" >"$LOG" 2>&1; then
  tail -1 "$LOG"
  HAP="$ROOT/entry/build/default/outputs/default/entry-default-unsigned.hap"
  if [ -f "$HAP" ]; then
    printf 'artifact: %s (%s bytes)\n' \
      "entry/build/default/outputs/default/entry-default-unsigned.hap" \
      "$(wc -c <"$HAP" | tr -d ' ')"
  fi
  exit 0
else
  rc=$?
fi
echo "BUILD FAILED (exit $rc); full log: .build/logs/build-quiet-latest.log"
for f in "$LOG" "$LOG_DIR/hvigor-latest.log"; do
  [ -f "$f" ] || continue
  grep -nE 'ERROR|Error:|error:|FAILED|Failed :|hvigor ERROR' "$f" | head -8 | cut -c1-240
done
exit "$rc"
