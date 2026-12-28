#!/usr/bin/env bash
# Install the L6 HAP, run its real Mega probe, and reassemble the PASS/FAIL
# report emitted in chunks through hilog. Requires an online emulator/device.
set -euo pipefail

EXP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$EXP_DIR/../.." && pwd)"
HDC="${HDC:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc}"
TARGET="${HDC_TARGET:-127.0.0.1:5555}"
BUNDLE="com.example.panohosl6"
ABILITY="EntryAbility"
HAP="${L6_HAP:-$EXP_DIR/entry/build/default/outputs/default/entry-default-unsigned.hap}"
LOG_DIR="${PAN_L6_BASE:-$REPO_ROOT/.build/go-feasibility}/logs"
HILOG_FILE="$LOG_DIR/l6-device-hilog.txt"
RESULT_FILE="$LOG_DIR/l6-result.json"
STEP_FILE="$LOG_DIR/l6-device-steps.txt"
mkdir -p "$LOG_DIR"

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

: > "$HILOG_FILE"
done_flag=0
for _ in $(seq 1 100); do
  sleep 3
  "$HDC" -t "$TARGET" shell "hilog -x | grep -F 'L6_' || true" 2>/dev/null | tr -d '\r' > "$HILOG_FILE" || true
  if grep -Fq 'L6_RESULT_END' "$HILOG_FILE"; then
    done_flag=1
    break
  fi
done

if [ "$done_flag" -ne 1 ]; then
  echo "no L6_RESULT_END within timeout; last hilog lines:" >&2
  tail -n 20 "$HILOG_FILE" >&2
  exit 1
fi

python3 - "$HILOG_FILE" "$RESULT_FILE" "$STEP_FILE" <<'PY'
import json, re, sys
hilog_file, result_file, step_file = sys.argv[1:]
text = open(hilog_file, encoding="utf-8", errors="replace").read()
parts = {}
end_count = None
steps = []
for line in text.splitlines():
    m = re.search(r"L6_RESULT_(\d{3})=(.*)$", line)
    if m:
        parts[int(m.group(1))] = m.group(2)
    m = re.search(r"L6_RESULT_END count=(\d+)", line)
    if m:
        end_count = int(m.group(1))
    m = re.search(r"L6_STEP=(.*)$", line)
    if m:
        steps.append(m.group(1).strip())
open(step_file, "w", encoding="utf-8").write("\n".join(steps) + "\n")
if end_count is None:
    raise SystemExit("missing result end marker")
missing = [i for i in range(end_count) if i not in parts]
if missing:
    raise SystemExit(f"missing result chunks: {missing}")
raw = "".join(parts[i] for i in range(end_count))
try:
    report = json.loads(raw)
except Exception as exc:
    raise SystemExit(f"result JSON invalid: {exc}; raw={raw[:500]}")
open(result_file, "w", encoding="utf-8").write(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
required = [
    "libraryLoaded", "originalProtocolReused", "commandDispatchReused",
    "shareDetected", "listReused", "progressReached", "pause", "pausedStable",
    "resumedDownloaded", "resume", "completed", "cancelProgress",
    "cancelRemoved", "cancelPartialGone", "cancelFinalGone",
]
print("steps:")
for s in steps:
    print("  " + s)
print("report summary:")
for key in ("status", "engineVersion", "provider", "pausedDownloaded", "resumedDownloaded",
            "downloaded", "fileSizeOnDisk", "verified", "sha256Actual", "sha256Expected",
            "errors"):
    print(f"  {key}={report.get(key)}")
problems = []
if report.get("status") != "PASS":
    problems.append("status != PASS")
for key in required:
    value = report.get(key)
    if key in ("resumedDownloaded",):
        if not isinstance(value, (int, float)) or value <= 0:
            problems.append(f"{key} invalid")
    elif value is not True:
        problems.append(f"{key} != true")
if report.get("pausedPartialExists") is not True:
    problems.append("pausedPartialExists != true")
if report.get("partialAfterComplete") is not False:
    problems.append("partialAfterComplete != false")
if report.get("downloaded") != report.get("fileSizeOnDisk") or report.get("downloaded") != 6423678:
    problems.append("size mismatch")
if report.get("sha256Actual") != report.get("sha256Expected"):
    problems.append("sha256 mismatch")
if problems:
    print("DEVICE_L6_FAIL: " + "; ".join(problems))
    raise SystemExit(1)
print("DEVICE_L6_PASS")
PY
echo "device report: $RESULT_FILE"
echo "device steps: $STEP_FILE"
