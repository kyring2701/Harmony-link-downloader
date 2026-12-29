#!/usr/bin/env python3
"""Deterministic cache key and validation helpers for libpanengine.so builds."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

BUILD_CONFIG = {
    "tags": "ohosnapi",
    "buildmode": "c-shared",
    "trimpath": True,
    "goos": "openharmony",
    "goarch": "arm64",
    "cgo_enabled": "1",
    "cgo_cflags": "-O2 -g -ftls-model=global-dynamic",
    "cgo_cxxflags": "-O2 -g -ftls-model=global-dynamic",
    "cgo_ldflags": "-Wl,-z,lazy",
    "ldflags": "-s -w -checklinkname=0 -linkmode external -extldflags \"-Wl,-z,lazy\"",
}


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def compute_key(root: Path, ohos_go_version: str, host_go_version: str) -> str:
    root = Path(root)
    h = hashlib.sha256()

    def add(name: str, payload: bytes):
        h.update(name.encode("utf-8"))
        h.update(b"\0")
        h.update(payload)
        h.update(b"\0")

    add("build_config", json.dumps(BUILD_CONFIG, sort_keys=True, separators=(",", ":")).encode())
    add("toolchain.ohos", ohos_go_version.encode())
    add("toolchain.host", host_go_version.encode())

    script = root / "tools" / "build_pan_engine.sh"
    add("tools/build_pan_engine.sh", script.read_bytes() if script.is_file() else b"")
    lock = root / "upstream.lock.json"
    add("upstream.lock.json", lock.read_bytes() if lock.is_file() else b"")
    patches_dir = root / "patches"
    if patches_dir.is_dir():
        for p in sorted(patches_dir.rglob("*")):
            if p.is_file():
                add("patches/" + p.relative_to(patches_dir).as_posix(), p.read_bytes())

    pan = root / "pan"
    if not pan.is_dir():
        raise SystemExit("missing pan directory: %s" % pan)
    files = []
    for dirpath, dirnames, filenames in os.walk(pan):
        dirnames[:] = sorted(d for d in dirnames if d not in ("vendor", "__pycache__", ".build"))
        for name in sorted(filenames):
            p = Path(dirpath) / name
            if p.is_file() and not p.is_symlink():
                files.append(p)
    for p in sorted(files):
        rel = p.relative_to(root).as_posix()
        add(rel, p.read_bytes())
    return h.hexdigest()


def parse_go_directive(go_mod: Path):
    m = re.search(r"(?m)^go\s+(\d+)\.(\d+)(?:\.(\d+))?\s*$",
                  go_mod.read_text(encoding="utf-8"))
    if not m:
        return None, None
    ver = "%s.%s.%s" % (m.group(1), m.group(2), m.group(3) or "0")
    return ver, tuple(int(x) for x in (m.group(1), m.group(2), m.group(3) or 0))


def check_cache(root: Path, key: str, target: Path, manifest: Path):
    if not target.is_file() or target.stat().st_size == 0:
        return False, "target missing or empty"
    if not manifest.is_file():
        return False, "manifest missing"
    lines = manifest.read_text(encoding="utf-8").splitlines()
    if not lines or lines[0].split()[0] != key:
        return False, "cache key changed"
    target_sha = None
    for line in lines[1:]:
        if line.startswith("target_sha256:"):
            target_sha = line.split(":", 1)[1].strip()
    if not target_sha:
        return False, "manifest has no target_sha256"
    if sha256_file(target) != target_sha:
        return False, "target file hash mismatch"
    return True, "cache hit"


def write_manifest(key: str, target: Path, manifest: Path, ohos_go_version: str, host_go_version: str):
    digest = sha256_file(target)
    content = (
        "%s  libpanengine.so\n"
        "target_sha256: %s\n"
        "toolchain: %s\n"
        "host_toolchain: %s\n"
    ) % (key, digest, ohos_go_version, host_go_version)
    manifest.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=manifest.name + ".", suffix=".tmp", dir=str(manifest.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(content)
        os.replace(tmp, manifest)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return digest


def guard_go(root: Path):
    root = Path(root)
    lock_path = root / "upstream.lock.json"
    go_mod = root / "pan" / "go.mod"
    if not lock_path.is_file():
        return False, "missing upstream.lock.json"
    if not go_mod.is_file():
        return False, "missing pan/go.mod"
    lock = json.loads(lock_path.read_text(encoding="utf-8"))
    go_lock = lock.get("go", {})
    compat = go_lock.get("compat", {})
    max_s = compat.get("max_validated_upstream_go")
    if not max_s:
        return False, "lock has no go.compat.max_validated_upstream_go"
    match = re.fullmatch(r"(\d+)\.(\d+)(?:\.(\d+))?", max_s)
    if not match:
        return False, "invalid go.compat.max_validated_upstream_go: %r" % max_s
    max_t = tuple(int(x or 0) for x in match.groups())
    directive, directive_t = parse_go_directive(go_mod)
    if directive is None:
        return False, "pan/go.mod has no valid go directive"
    if directive_t > max_t:
        return False, ("Go directive %s exceeds validated compatibility range (max %s, OHOS %s); "
                       "update the Go compatibility layer after real verification before syncing"
                       % (directive, max_s, go_lock.get("ohos_toolchain", "unknown")))
    if go_lock.get("upstream_go_directive") and go_lock["upstream_go_directive"] != directive:
        return False, ("pan/go.mod go directive %s differs from locked upstream %s; "
                       "dependency declaration was modified without lock update"
                       % (directive, go_lock["upstream_go_directive"]))
    base_hash = lock.get("upstream", {}).get("baseline_hashes", {}).get("pan/go.mod")
    if base_hash and sha256_file(go_mod) != base_hash:
        return False, "local pan/go.mod was modified; isolate compatibility rewrite to build copy only"
    return True, "go compatibility guard ok (upstream=%s max=%s)" % (directive, max_s)


def main(argv=None):
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    k = sub.add_parser("key")
    k.add_argument("--root", default=str(ROOT))
    k.add_argument("--ohos-go-version", required=True)
    k.add_argument("--host-go-version", required=True)
    c = sub.add_parser("check")
    c.add_argument("--root", default=str(ROOT))
    c.add_argument("--key", required=True)
    c.add_argument("--target", required=True)
    c.add_argument("--manifest", required=True)
    w = sub.add_parser("write-manifest")
    w.add_argument("--key", required=True)
    w.add_argument("--target", required=True)
    w.add_argument("--manifest", required=True)
    w.add_argument("--ohos-go-version", required=True)
    w.add_argument("--host-go-version", required=True)
    g = sub.add_parser("guard-go")
    g.add_argument("--root", default=str(ROOT))
    args = ap.parse_args(argv)
    if args.cmd == "key":
        print(compute_key(Path(args.root).resolve(), args.ohos_go_version, args.host_go_version))
        return 0
    if args.cmd == "check":
        ok, msg = check_cache(Path(args.root).resolve(), args.key, Path(args.target), Path(args.manifest))
        print(msg, file=sys.stderr)
        return 0 if ok else 1
    if args.cmd == "write-manifest":
        digest = write_manifest(args.key, Path(args.target), Path(args.manifest),
                                args.ohos_go_version, args.host_go_version)
        print(digest)
        return 0
    if args.cmd == "guard-go":
        ok, msg = guard_go(Path(args.root).resolve())
        print(msg, file=sys.stderr)
        return 0 if ok else 1
    return 2


if __name__ == "__main__":
    sys.exit(main())
