#!/usr/bin/env python3
"""Validate docs/PARITY.md and extract a compact Android/Harmony feature inventory.

Usage:
  python3 tools/check_parity.py            # validate table only
  python3 tools/check_parity.py --extract  # also refresh docs/parity_inventory.json
"""
import argparse
import collections
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANDROID_APP = ROOT / "android/app/src/main/java/com/videodl/app"
MANIFEST = ROOT / "android/app/src/main/AndroidManifest.xml"
PAN_MAIN = ROOT / "pan/cmd/pan-engine/main.go"
PARITY = ROOT / "docs/PARITY.md"
INVENTORY = ROOT / "docs/parity_inventory.json"
INDEX = ROOT / "entry/src/main/ets/pages/Index.ets"
BRIDGE_PY = ROOT / "python/bridge.py"

STATUSES = [
    "未实现", "部分实现", "已实现未测试", "模拟器验证通过",
    "真机验证通过", "平台限制", "外部环境阻塞",
]
PATH_RE = re.compile(r"(?:android|python|pan|entry|tools|docs|AppScope)/[A-Za-z0-9_./-]+")


def read(path):
    return path.read_text(encoding="utf-8") if path.is_file() else ""


def extract_inventory():
    composables = {}
    bridge_calls = set()
    prefs = set()
    for kt in sorted(ANDROID_APP.glob("*.kt")):
        text = read(kt)
        names = re.findall(r"@Composable\s*(?:private\s+|internal\s+)?fun\s+([A-Za-z0-9_]+)", text)
        if names:
            composables[kt.name] = names
        bridge_calls.update(re.findall(r'callAttr\("([A-Za-z0-9_]+)"', text))
        for key in re.findall(r'(?:getInt|getBoolean|getString|putInt|putBoolean|putString|remove)\("([a-z0-9_]+)"', text):
            prefs.add(key)
    manifest = read(MANIFEST)
    components = re.findall(
        r'<(?:activity|service|receiver|provider)[^>]*?android:name="([^"]+)"', manifest, re.S)
    permissions = re.findall(r'<uses-permission[^>]*?android:name="([^"]+)"', manifest, re.S)
    go_methods = re.findall(r'^\s*"([A-Za-z0-9]+)":\s*\{', read(PAN_MAIN), re.M)
    harmony_index = read(INDEX)
    builders = re.findall(r"@Builder\s*\n\s*([A-Za-z0-9_]+)\s*\(", harmony_index)
    harmony_calls = set()
    for ets in sorted((ROOT / "entry/src/main/ets").rglob("*.ets")):
        text = read(ets)
        harmony_calls.update(re.findall(r"callBridge\('([a-z0-9_]+)'", text))
        harmony_calls.update(re.findall(r"linkdown\.invoke\('([a-z0-9_]+)'", text))
    harmony_calls = sorted(harmony_calls)
    base_tokens = []
    dark_tokens = []
    for rel, bucket in ((("entry/src/main/resources/base/element/color.json"), base_tokens),
                        (("entry/src/main/resources/dark/element/color.json"), dark_tokens)):
        data = json.loads(read(ROOT / rel) or "{}")
        bucket.extend(item["name"] for item in data.get("color", []))
    generated = read(ROOT / "entry/src/main/ets/generated/PythonRev.ets")
    rev_match = re.search(r"PY_REV:\s*string\s*=\s*'([^']+)'", generated)
    return {
        "android": {
            "composables_by_file": composables,
            "bridge_calls": sorted(bridge_calls),
            "prefs_keys": sorted(prefs),
            "manifest_components": components,
            "manifest_permissions": permissions,
            "go_engine_methods": go_methods,
        },
        "harmony": {
            "index_builders": builders,
            "bridge_calls": harmony_calls,
            "bridge_py_exists": BRIDGE_PY.is_file(),
            "theme_tokens": base_tokens,
            "theme_tokens_missing_in_dark": sorted(set(base_tokens) - set(dark_tokens)),
            "python_rev": rev_match.group(1) if rev_match else "",
        },
    }


def parse_table():
    rows, errors = [], []
    for lineno, line in enumerate(read(PARITY).splitlines(), 1):
        if not line.startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if not cells or not re.fullmatch(r"[A-Z]+-\d+", cells[0]):
            continue
        if len(cells) != 9:
            errors.append(f"PARITY.md:{lineno}: {cells[0]} expected 9 columns, got {len(cells)}")
            continue
        ident, module, src, impl, deps, status, test, prio, limits = cells
        if status not in STATUSES:
            errors.append(f"PARITY.md:{lineno}: {ident} invalid status {status!r}")
        if status in ("模拟器验证通过", "真机验证通过") and "通过" not in test:
            errors.append(f"PARITY.md:{lineno}: {ident} verified status needs test evidence")
        if status != "未实现" and impl in ("—", "-", ""):
            errors.append(f"PARITY.md:{lineno}: {ident} non-empty implementation path required")
        for token in PATH_RE.findall(src) + PATH_RE.findall(impl):
            if not (ROOT / token).exists():
                errors.append(f"PARITY.md:{lineno}: {ident} missing path {token}")
        rows.append(dict(id=ident, module=module, android=src, harmony=impl, deps=deps,
                         status=status, test=test, priority=prio, limits=limits))
    seen = set()
    for row in rows:
        if row["id"] in seen:
            errors.append(f"duplicate feature id {row['id']}")
        seen.add(row["id"])
    return rows, errors


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--extract", action="store_true", help="write docs/parity_inventory.json")
    args = parser.parse_args()
    inv = extract_inventory()
    if args.extract:
        INVENTORY.write_text(json.dumps(inv, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    rows, errors = parse_table()
    if errors:
        print("\n".join(errors[:30]))
        print(f"FAILED: {len(errors)} parity issue(s)")
        return 1
    counts = collections.Counter(r["status"] for r in rows)
    modules = collections.Counter(r["id"].split("-", 1)[0] for r in rows)
    a = inv["android"]
    h = inv["harmony"]
    print("extracted: composables=%d (%d files) bridge_calls=%d prefs_keys=%d go_methods=%d manifest_components=%d" % (
        sum(len(v) for v in a["composables_by_file"].values()), len(a["composables_by_file"]),
        len(a["bridge_calls"]), len(a["prefs_keys"]), len(a["go_engine_methods"]),
        len(a["manifest_components"])))
    print("harmony: builders=%d bridge_calls=%d theme_tokens=%d dark_missing=%d python_rev=%s" % (
        len(h["index_builders"]), len(h["bridge_calls"]), len(h["theme_tokens"]),
        len(h["theme_tokens_missing_in_dark"]), h["python_rev"] or "missing"))
    print("parity: rows=%d groups=%d" % (len(rows), len(modules)))
    print("status: " + ", ".join(f"{s}={counts.get(s, 0)}" for s in STATUSES))
    print("groups: " + ", ".join(f"{m}={n}" for m, n in sorted(modules.items())))
    if args.extract:
        print("wrote docs/parity_inventory.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
