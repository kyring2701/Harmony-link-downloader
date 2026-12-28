#!/usr/bin/env bash
# Repack rawfile/python312.zip from a prepared CPython staging directory.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGE="${1:-/tmp/ohos_py_stage}"
cp "$ROOT/python/bridge.py" "$STAGE/lib/python3.12/site-packages/bridge.py"
rm -f "$ROOT/entry/src/main/resources/rawfile/python312.zip"
(cd "$STAGE" && zip -qr -6 "$ROOT/entry/src/main/resources/rawfile/python312.zip" lib certs -x '*__pycache__*' '*.pyc')
echo "OK: $ROOT/entry/src/main/resources/rawfile/python312.zip"
