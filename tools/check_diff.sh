#!/usr/bin/env bash
# Review the worktree change surface before continuing or publishing.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "== status =="
git status --short
echo "== diff --stat =="
git diff --stat
echo "== diff --name-status =="
git diff --name-status
echo "== untracked =="
git ls-files --others --exclude-standard

rc=0
echo "== diff --check =="
if ! git diff --check; then
  rc=1
fi

if git diff --name-status | grep -qE '^D[[:space:]]'; then
  echo "WARN: tracked files were deleted; review before committing"
fi
if { git status --porcelain; } | grep -qE '\.(hap|app|logs?)$|(^|/)\.build/|(^|/)cookies/'; then
  echo "WARN: generated artifacts or secrets are visible to git; keep them untracked"
fi
exit "$rc"
