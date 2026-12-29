#!/usr/bin/env bash
# Deterministic packer wrapper. All Gradle syncPythonCore files, Android bridge,
# OHOS Python sources, fonts/resources and generated app/_bundled.py are managed
# by tools/python_pack.py. No /tmp staging; runtime/third-party ZIP entries kept.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 "$ROOT/tools/python_pack.py" --root "$ROOT" "$@"
