#!/usr/bin/env python3
"""Harmony-link-downloader upstream baseline, sync, patch and verification tool.

Commands:
  check                       verify lock/patch/local managed-source state
  status                      fetch latest upstream main SHA and classify (read-only)
  sync --dry-run [--commit]  plan update (no commit => latest upstream main), no writes
  sync --commit <SHA>        safely apply allowed managed-source changes
  verify [--hap PATH]        full check + python zip/rev/HAP verification
  lock --commit <SHA>        regenerate the machine-readable upstream lock
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path, PurePosixPath
import fnmatch

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import python_pack  # noqa: E402

ROOT = HERE.parent
REPO_URL = "https://github.com/MoyerZhang-Claude/link-downloader"
LOCK_REL = "upstream.lock.json"
SCHEMA = 1
DEFAULT_PATCHES = [
    {"id": "fastdl-ohos-speed-limit", "path": "patches/0001-fastdl-ohos-speed-limit.patch",
     "target": "app/fastdl.py"},
    {"id": "pan-engine-ohos-speed-limit", "path": "patches/0002-pan-engine-ohos-speed-limit.patch",
     "target": "pan/cmd/pan-engine/main.go"},
    {"id": "queue-ohos-speed-limit", "path": "patches/0003-queue-ohos-speed-limit.patch",
     "target": "pan/internal/queue/manager.go"},
    {"id": "bridge-download", "path": "patches/0004-bridge-download.patch",
     "target": "android/app/src/main/python/bridge_download.py"},
]
OHOS_GO_PROTECTED = {
    "pan/cmd/pan-engine/ohos_export.go",
    "pan/cmd/pan-engine/native_event_pipe.go",
    "pan/cmd/pan-engine/native_event_pipe_test.go",
}
PROTECTED_LIST = [
    "README.md", "AGENTS.md", "docs/**", ".github/**", "python/**", "entry/**",
    "signing/**", "*.jks", "*.keystore", "*.so", "*.hap",
    *sorted(OHOS_GO_PROTECTED),
]


class UpstreamError(Exception):
    pass


class PatchConflict(Exception):
    pass


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_path(path: Path) -> str:
    if not path.is_file():
        return ""
    return sha256_bytes(path.read_bytes())


def lock_json_bytes(lock) -> bytes:
    return (json.dumps(lock, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode("utf-8")


def atomic_write(path: Path, data: bytes) -> None:
    python_pack.atomic_write(path, data)


def _raw_atomic_write(path: Path, data: bytes) -> None:
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def load_lock(root: Path, required=True):
    return python_pack.load_lock(root, required=required)


def git_run(repo: Path, args, check=True, binary=False):
    cmd = ["git", "-C", str(repo)] + list(args)
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and p.returncode != 0:
        msg = p.stderr.decode("utf-8", "replace").strip().splitlines()
        raise UpstreamError("git %s failed: %s" % (" ".join(args), msg[0] if msg else "unknown"))
    if p.returncode != 0:
        return p
    if binary:
        return p.stdout
    return p.stdout.decode("utf-8", "replace")


def ensure_commit(root: Path, ref: str, repo_arg=None):
    if not ref or len(ref) < 7 or len(ref) > 40 or any(c not in "0123456789abcdefABCDEF" for c in ref):
        raise UpstreamError("invalid commit SHA: %r" % ref)
    candidates = []
    if repo_arg:
        candidates.append(Path(repo_arg).resolve())
    if os.environ.get("UPSTREAM_GIT_DIR"):
        candidates.append(Path(os.environ["UPSTREAM_GIT_DIR"]).resolve())
    if (root / ".git").exists():
        candidates.append(root)
    candidates.append(root / ".build" / "upstream-cache" / "link-downloader.git")
    for cand in candidates:
        if not cand.exists():
            continue
        p = subprocess.run(["git", "-C", str(cand), "rev-parse", "--verify", "--quiet",
                            ref + "^{commit}"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if p.returncode == 0:
            return p.stdout.decode().strip(), cand
    if repo_arg:
        raise UpstreamError("commit %s not found in upstream repo %s" % (ref, repo_arg))
    cache = root / ".build" / "upstream-cache" / "link-downloader.git"
    cache.parent.mkdir(parents=True, exist_ok=True)
    if not (cache / "HEAD").exists():
        subprocess.run(["git", "init", "--bare", str(cache)], stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, check=True)
    p = subprocess.run(["git", "-C", str(cache), "fetch", "--quiet", REPO_URL, ref],
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        raise UpstreamError("unable to fetch upstream commit %s: %s" % (
            ref, p.stderr.decode("utf-8", "replace").strip().splitlines()[:1]))
    full = git_run(cache, ["rev-parse", "--verify", ref + "^{commit}"]).strip()
    return full, cache


def ls_tree(repo: Path, commit: str):
    raw = git_run(repo, ["ls-tree", "-r", "-z", commit], binary=True)
    entries = {}
    for rec in raw.split(b"\0"):
        if not rec:
            continue
        meta, raw_path = rec.split(b"\t", 1)
        mode, typ, obj = meta.decode("ascii").split()
        try:
            path = raw_path.decode("utf-8")
        except UnicodeDecodeError:
            raise UpstreamError("non-UTF-8 path in upstream tree")
        p = PurePosixPath(path)
        if path.startswith("/") or ".." in p.parts or "\\" in path:
            raise UpstreamError("unsafe path in upstream tree: %r" % path)
        entries[path] = {"mode": mode, "sha": obj, "symlink": mode == "120000"}
    return entries


def read_blob(repo: Path, obj_sha: str) -> bytes:
    return git_run(repo, ["cat-file", "blob", obj_sha], binary=True)


def read_tree_file(repo: Path, tree, path: str):
    entry = tree.get(path)
    if entry is None:
        return None
    if entry["symlink"]:
        raise UpstreamError("upstream entry is a symlink and is rejected: %s" % path)
    return read_blob(repo, entry["sha"])


def is_license(path: str) -> bool:
    base = PurePosixPath(path).name.lower()
    if base.startswith(("license", "copying", "notice", "authors")) or base == "ofl.txt":
        return True
    if "/licenses/" in "/" + path or path.startswith("notices/"):
        return True
    return False


def is_protected(path: str) -> bool:
    if path in OHOS_GO_PROTECTED:
        return True
    if path in ("README.md", "AGENTS.md", "移植复盘.txt"):
        return True
    if path.startswith(("docs/", ".github/", "python/", "entry/", "skills/")):
        return True
    if path.startswith("signing/") or path.startswith("签名"):
        return True
    name = PurePosixPath(path).name
    if name in ("local.properties", "keystore.properties"):
        return True
    if path.lower().endswith((".so", ".hap", ".jks", ".keystore", ".p12", ".mobileprovision")):
        return True
    return False


def shared_files_at(repo: Path, tree, patterns):
    """Resolve Gradle shared app patterns against an upstream tree."""
    files = {}
    explicit = []
    for pattern in patterns:
        if "*" in pattern:
            pat_parts = pattern.split("/")
            for path in sorted(tree):
                if not path.startswith("app/"):
                    continue
                rel = path[len("app/"):]
                rel_parts = rel.split("/")
                if len(rel_parts) != len(pat_parts):
                    continue
                if all(fnmatch.fnmatchcase(a, b) for a, b in zip(rel_parts, pat_parts)):
                    if tree[path]["symlink"]:
                        raise UpstreamError("symlink in shared scope rejected: %s" % path)
                    files[rel] = path
        else:
            path = "app/" + pattern
            if path not in tree:
                raise UpstreamError("required shared file missing in upstream: %s" % path)
            if tree[path]["symlink"]:
                raise UpstreamError("symlink in shared scope rejected: %s" % path)
            explicit.append(pattern)
            files[pattern] = path
    if not files:
        raise UpstreamError("empty shared file set")
    return files, explicit


def build_baseline_hashes(repo: Path, tree, patterns):
    hashes = {}
    shared, _ = shared_files_at(repo, tree, patterns)
    for rel, path in shared.items():
        hashes[path] = sha256_bytes(read_blob(repo, tree[path]["sha"]))
    bridge_prefix = "android/app/src/main/python/"
    for path in sorted(tree):
        if path.startswith(bridge_prefix):
            if tree[path]["symlink"]:
                raise UpstreamError("symlink in Android bridge scope rejected: %s" % path)
            hashes[path] = sha256_bytes(read_blob(repo, tree[path]["sha"]))
    for path in sorted(tree):
        if path.startswith("pan/"):
            if path in OHOS_GO_PROTECTED:
                continue
            if tree[path]["symlink"]:
                raise UpstreamError("symlink in Go scope rejected: %s" % path)
            hashes[path] = sha256_bytes(read_blob(repo, tree[path]["sha"]))
    return hashes, shared


def classify(path: str, shared_paths, patch_targets):
    if path in patch_targets:
        return "ohos_patch_hit"
    if is_license(path):
        return "license"
    if is_protected(path):
        return "ohos_protected"
    if path in shared_paths:
        return "shared_python"
    if path.startswith("android/app/src/main/python/"):
        return "android_bridge"
    if path.startswith("pan/"):
        if path.endswith(".go"):
            return "go_provider_logic"
        if path == "pan/protocol.json":
            return "go_protocol"
        if path in ("pan/go.mod", "pan/go.sum") or path.startswith("pan/vendor/"):
            return "go_dependencies_toolchain"
        return "unknown"
    if path.startswith("android/"):
        if (path.endswith(".gradle") or path.endswith(".gradle.kts")
                or "/gradle/wrapper/" in path or path in (
                    "android/gradle.properties", "android/settings.gradle.kts",
                    "android/gradle/wrapper/gradle-wrapper.properties")):
            return "build_script"
        return "android_desktop_ui_reference"
    if path.startswith("tools/") or path.endswith((".spec", ".bat")) or path.startswith("installer"):
        return "build_script"
    if path in ("requirements.txt", "constraints.txt"):
        return "python_dependencies"
    return "unknown"


def apply_patch_to_content(patch_bytes: bytes, rel: str, base_bytes: bytes) -> bytes:
    if not patch_bytes.strip():
        return base_bytes
    with tempfile.TemporaryDirectory(prefix="ohos-patch-") as td:
        td_path = Path(td)
        target = td_path / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(base_bytes)
        patch_path = td_path / "change.patch"
        patch_path.write_bytes(patch_bytes)
        for flag in ("--check", None):
            args = ["git", "apply"] + ([flag] if flag else []) + [str(patch_path)]
            p = subprocess.run(args, cwd=str(td_path), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            if p.returncode != 0:
                msg = p.stderr.decode("utf-8", "replace").strip().splitlines()
                raise PatchConflict(msg[0] if msg else "git apply failed")
        return target.read_bytes()


def make_git_patch(rel: str, base_bytes: bytes, new_bytes: bytes) -> bytes:
    if base_bytes == new_bytes:
        return b""
    with tempfile.TemporaryDirectory(prefix="ohos-patchgen-") as td:
        td_path = Path(td)
        for side, payload in (("a", base_bytes), ("b", new_bytes)):
            p = td_path / side / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(payload)
        p = subprocess.run(["git", "diff", "--no-index", "--no-prefix", "--",
                            "a/" + rel, "b/" + rel],
                           cwd=str(td_path), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if p.returncode not in (0, 1):
            raise UpstreamError("git diff failed generating patch for %s" % rel)
        return p.stdout


def parse_gradle_item_names(text: str):
    info = python_pack.parse_gradle_text(text)
    return info


def diff_trees(tree_old, tree_new):
    changed = []
    old_paths = set(tree_old)
    new_paths = set(tree_new)
    deleted = sorted(old_paths - new_paths)
    added = sorted(new_paths - old_paths)
    # Pair exact blob matches as renames for reporting.
    add_by_sha = {}
    for p in added:
        add_by_sha.setdefault(tree_new[p]["sha"], []).append(p)
    rename_new = set()
    for p in deleted:
        candidates = add_by_sha.get(tree_old[p]["sha"], [])
        if candidates:
            newp = candidates.pop(0)
            rename_new.add(newp)
            changed.append({"status": "R", "old": p, "new": newp,
                            "old_sha": tree_old[p]["sha"], "new_sha": tree_new[newp]["sha"]})
        else:
            changed.append({"status": "D", "old": p, "new": None,
                            "old_sha": tree_old[p]["sha"], "new_sha": None})
    for p in added:
        if p in rename_new:
            continue
        changed.append({"status": "A", "old": None, "new": p,
                        "old_sha": None, "new_sha": tree_new[p]["sha"]})
    for p in sorted(old_paths & new_paths):
        if tree_old[p]["sha"] != tree_new[p]["sha"]:
            changed.append({"status": "M", "old": p, "new": p,
                            "old_sha": tree_old[p]["sha"], "new_sha": tree_new[p]["sha"]})
    return changed


def verify_patch_entries(root: Path, lock, repo: Path, tree, baseline_hashes):
    errors = []
    patch_entries = lock.get("patches", [])
    if not patch_entries:
        errors.append("lock has no patches")
    # Several controlled patches may refine the same upstream file. Replay all
    # patches for a target in lock order and compare the final workspace state.
    by_target = {}
    for pe in patch_entries:
        rel = pe.get("target")
        ppath = root / pe.get("path", "")
        if not rel or not pe.get("path"):
            errors.append("patch entry missing target/path")
            continue
        if not ppath.is_file():
            errors.append("patch file missing: %s" % pe.get("path"))
            continue
        pbytes = ppath.read_bytes()
        if sha256_bytes(pbytes) != pe.get("sha256"):
            errors.append("patch hash mismatch: %s" % pe.get("path"))
        if rel not in tree or rel not in baseline_hashes:
            errors.append("patch target absent from upstream baseline: %s" % rel)
            continue
        by_target.setdefault(rel, []).append((pe.get("path", ""), pbytes))
    for rel, entries in by_target.items():
        result = read_tree_file(repo, tree, rel)
        replay_ok = True
        for ppath, pbytes in entries:
            try:
                result = apply_patch_to_content(pbytes, rel, result)
            except PatchConflict as exc:
                errors.append("patch conflict replaying %s: %s" % (ppath, exc))
                replay_ok = False
                break
        if not replay_ok:
            continue
        ws = root / rel
        if not ws.is_file():
            errors.append("patched target missing in workspace: %s" % rel)
        elif ws.read_bytes() != result:
            errors.append("patched target differs from workspace: %s" % rel)
    return errors


def check_report(root: Path, repo_arg=None, verify=False, hap=None):
    errors = []
    try:
        lock = load_lock(root)
    except Exception as exc:
        return {"ok": False, "command": "verify" if verify else "check", "errors": [str(exc)]}
    old_commit = lock.get("upstream", {}).get("verified_commit")
    try:
        full_commit, repo = ensure_commit(root, old_commit, repo_arg)
        tree = ls_tree(repo, full_commit)
    except UpstreamError as exc:
        return {"ok": False, "command": "verify" if verify else "check",
                "errors": ["cannot resolve locked upstream commit: %s" % exc]}
    try:
        gradle = python_pack.parse_gradle(root)
        deps = lock.get("python", {}).get("dependencies", {})
        expected_deps = gradle["installDependencies"]
        if deps != expected_deps:
            errors.append("Python dependency version mismatch: gradle=%s lock=%s" % (expected_deps, deps))
        baseline, shared = build_baseline_hashes(repo, tree, gradle["patterns"])
    except Exception as exc:
        return {"ok": False, "command": "verify" if verify else "check", "errors": [str(exc)]}
    if baseline != lock.get("upstream", {}).get("baseline_hashes"):
        # Find a compact sample of differing keys.
        lb = lock.get("upstream", {}).get("baseline_hashes", {})
        diffs = sorted(set(baseline) ^ set(lb)) + sorted(
            k for k in set(baseline) & set(lb) if baseline[k] != lb[k])[:5]
        errors.append("lock baseline hashes do not match upstream commit (e.g. %s)" % diffs[:5])
    patch_targets = {p.get("target") for p in lock.get("patches", [])}
    errors.extend(verify_patch_entries(root, lock, repo, tree, baseline))
    drift = []
    # Compare workspace managed files with lock baseline (except patch targets).
    for path, expected in sorted(baseline.items()):
        if path in patch_targets:
            continue
        ws = root / path
        actual = sha256_path(ws) if ws.is_file() else None
        if actual != expected:
            cat = classify(path, set(shared.values()), patch_targets)
            drift.append({"path": path, "category": cat,
                          "status": "missing" if actual is None else "modified"})
    # Extra workspace files in managed writable scopes.
    try:
        shared_now, _ = python_pack.resolve_shared(root / "app", gradle["patterns"])
        for rel in sorted(shared_now):
            path = "app/" + rel
            if path not in baseline:
                drift.append({"path": path, "category": "shared_python", "status": "added_local"})
    except Exception as exc:
        errors.append(str(exc))
    bridge_dir = root / "android/app/src/main/python"
    if bridge_dir.is_dir():
        for p in sorted(bridge_dir.rglob("*")):
            if p.is_file() and not p.is_symlink():
                rel = p.relative_to(root).as_posix()
                if rel not in baseline:
                    drift.append({"path": rel, "category": "android_bridge", "status": "added_local"})
    pan_dir = root / "pan"
    if pan_dir.is_dir():
        for p in sorted(pan_dir.rglob("*.go")):
            if p.is_file() and not p.is_symlink():
                rel = p.relative_to(root).as_posix()
                if rel not in baseline and rel not in OHOS_GO_PROTECTED:
                    drift.append({"path": rel, "category": "go_provider_logic", "status": "added_local"})
    for d in drift:
        errors.append("unexpected local drift (%s): %s %s" % (d["category"], d["status"], d["path"]))
    result = {
        "ok": not errors,
        "command": "verify" if verify else "check",
        "upstream_commit": full_commit,
        "lock_commit": old_commit,
        "baseline_files": len(baseline),
        "patches": len(lock.get("patches", [])),
        "drift": drift,
        "errors": errors,
    }
    if verify:
        zr = python_pack.verify_zip(root)
        result["python"] = zr
        if not zr["ok"]:
            result["errors"].extend("python: " + e for e in zr["errors"])
        if hap:
            hr = python_pack.verify_hap(root, Path(hap))
            result["hap"] = hr
            if not hr["ok"]:
                result["errors"].extend("hap: " + e for e in hr["errors"])
        result["ok"] = not result["errors"]
    return result


def _write_report(root: Path, name: str, report, report_path=None):
    path = Path(report_path) if report_path else root / ".build" / "reports" / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes((json.dumps(report, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode())
    return path


TXN_ROOT_REL = ".build/transactions"


def resolve_latest_main(root: Path, repo_arg=None):
    """Resolve the latest upstream main SHA explicitly; never falls back to lock."""
    if repo_arg:
        cand = Path(repo_arg)
        if cand.exists():
            rp = cand if cand.is_dir() else cand.parent
            for ref in ("refs/heads/main", "refs/heads/master", "HEAD"):
                r = subprocess.run(["git", "-C", str(rp), "rev-parse", "--verify", ref + "^{commit}"],
                                   capture_output=True, text=True)
                if r.returncode == 0 and re.fullmatch(r"[0-9a-f]{40}", r.stdout.strip()):
                    return r.stdout.strip()
            raise UpstreamError("cannot resolve main/HEAD in local upstream repo: %s" % repo_arg)
    url = repo_arg or REPO_URL
    env = dict(os.environ)
    env["GIT_TERMINAL_PROMPT"] = "0"
    try:
        r = subprocess.run(["git", "ls-remote", url, "refs/heads/main"],
                           capture_output=True, text=True, env=env, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise UpstreamError("failed to query upstream latest main (%s): %s" % (url, exc))
    if r.returncode != 0:
        raise UpstreamError("failed to query upstream latest main (%s): %s" % (
            url, (r.stderr or r.stdout).strip() or "git ls-remote failed"))
    parts = r.stdout.strip().split()
    if len(parts) < 1 or not re.fullmatch(r"[0-9a-f]{40}", parts[0]):
        raise UpstreamError("upstream repository has no refs/heads/main: %s" % url)
    return parts[0]


def _git_dirty_paths(root: Path):
    """Return {rel: XY} for changed/staged/deleted/renamed/untracked paths if root is a git worktree."""
    if not (root / ".git").exists():
        return {}
    env = dict(os.environ)
    env["GIT_TERMINAL_PROMPT"] = "0"
    try:
        r = subprocess.run(["git", "-C", str(root), "status", "--porcelain=v1", "-z",
                            "--untracked-files=all"], capture_output=True, env=env)
    except OSError:
        return {}
    if r.returncode != 0:
        return {}
    tokens = r.stdout.split(b"\0")
    dirty = {}
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        if not tok:
            i += 1
            continue
        line = tok.decode("utf-8", "replace")
        if len(line) < 4:
            i += 1
            continue
        xy, path = line[:2], line[3:]
        dirty[path] = xy
        if xy[0] in "RC" or xy[1] in "RC":
            i += 1
            if i < len(tokens) and tokens[i]:
                dirty[tokens[i].decode("utf-8", "replace")] = xy
        i += 1
    return dirty


def _path_problem(root: Path, rel: str):
    if not rel or not isinstance(rel, str):
        return "empty path"
    if rel.startswith("/") or "\\" in rel:
        return "unsafe path: %s" % rel
    parts = PurePosixPath(rel).parts
    if not parts or any(p in ("..", "", ".") for p in parts):
        return "path traversal/unsafe path: %s" % rel
    if parts[0] in (".git", ".build"):
        return "protected path: %s" % rel
    cur = root
    for part in parts[:-1]:
        cur = cur / part
        if cur.is_symlink():
            return "symlink parent: %s" % rel
    p = root / rel
    if p.is_symlink():
        return "symlink destination: %s" % rel
    if p.exists() and not p.is_file():
        return "type conflict (not a regular file): %s" % rel
    return None


def _txn_dir(root: Path):
    return root / TXN_ROOT_REL


def _sha_or_none(data):
    return sha256_bytes(data) if data is not None else None


def _restore_entry(root: Path, tdir: Path, entry):
    """Restore one backed-up entry and verify content and mode. Returns list of errors."""
    errors = []
    rel = entry.get("path", "")
    problem = _path_problem(root, rel)
    if problem:
        return ["rollback blocked (%s): %s" % (problem, rel)]
    p = root / rel
    old_bytes = None
    if entry.get("existed"):
        bname = Path(entry.get("backup", "")).name
        bpath = tdir / "backup" / bname
        if not bname or not bpath.is_file():
            return ["rollback backup missing: %s" % rel]
        old_bytes = bpath.read_bytes()
        if sha256_bytes(old_bytes) != entry.get("old_sha256"):
            return ["rollback backup checksum mismatch: %s" % rel]
    try:
        if old_bytes is None:
            if p.exists():
                p.unlink()
        else:
            p.parent.mkdir(parents=True, exist_ok=True)
            python_pack.atomic_write(p, old_bytes)
            if entry.get("mode") is not None:
                os.chmod(p, int(entry["mode"]))
    except OSError as exc:
        return ["rollback write failed %s: %s" % (rel, exc)]
    if old_bytes is None:
        if p.exists():
            errors.append("rollback verification failed (still exists): %s" % rel)
    else:
        try:
            if not p.is_file() or p.read_bytes() != old_bytes:
                errors.append("rollback verification failed (content): %s" % rel)
            elif entry.get("mode") is not None and (os.stat(p).st_mode & 0o777) != int(entry["mode"]):
                errors.append("rollback verification failed (mode): %s" % rel)
        except OSError as exc:
            errors.append("rollback verification failed %s: %s" % (rel, exc))
    return errors


def recover_transactions(root: Path):
    """Rollback interrupted (non-committed) transactions without overwriting later user changes."""
    out = {"recovered": [], "removed": [], "conflicts": [], "errors": []}
    troot = _txn_dir(root)
    if not troot.is_dir():
        return out
    for tdir in sorted(troot.iterdir()):
        if not tdir.is_dir():
            continue
        jpath = tdir / "journal.json"
        if not jpath.is_file():
            out["errors"].append("transaction directory without journal: %s" % tdir.name)
            continue
        try:
            journal = json.loads(jpath.read_text(encoding="utf-8"))
        except Exception as exc:
            out["errors"].append("unreadable transaction journal %s: %s" % (tdir.name, exc))
            continue
        tid = journal.get("id", tdir.name)
        if journal.get("state") == "committed":
            shutil.rmtree(tdir, ignore_errors=True)
            out["removed"].append(tid)
            continue
        entries = journal.get("entries", [])
        pending = []
        conflict = False
        for entry in entries:
            rel = entry.get("path", "")
            problem = _path_problem(root, rel)
            if problem:
                out["conflicts"].append({"transaction": tid, "path": rel, "reason": problem})
                conflict = True
                continue
            p = root / rel
            cur = sha256_bytes(p.read_bytes()) if p.is_file() else None
            if cur == entry.get("new_sha256"):
                pending.append(entry)
            elif cur == entry.get("old_sha256"):
                continue
            else:
                out["conflicts"].append({
                    "transaction": tid, "path": rel,
                    "reason": "file changed after interrupted transaction; refusing to overwrite later user change"})
                conflict = True
        if conflict:
            continue
        errs = []
        for entry in pending:
            errs.extend(_restore_entry(root, tdir, entry))
        if errs:
            out["errors"].extend(errs)
            continue
        shutil.rmtree(tdir, ignore_errors=True)
        out["recovered"].append(tid)
    return out


def apply_transaction(root: Path, writes):
    """Back up touched files, apply writes atomically, verify, or rollback and verify."""
    txn_id = time.strftime("%Y%m%dT%H%M%S") + "-" + uuid.uuid4().hex[:8]
    tdir = _txn_dir(root) / txn_id
    backup_dir = tdir / "backup"
    backup_dir.mkdir(parents=True, exist_ok=False)
    entries = []
    for idx, (rel, data) in enumerate(writes):
        problem = _path_problem(root, rel)
        if problem:
            shutil.rmtree(tdir, ignore_errors=True)
            raise UpstreamError("refusing unsafe transaction path: %s" % problem)
        p = root / rel
        old = p.read_bytes() if p.is_file() else None
        mode = (os.stat(p).st_mode & 0o777) if old is not None else None
        backup_name = "%04d.bin" % idx
        if old is not None:
            (backup_dir / backup_name).write_bytes(old)
            os.chmod(backup_dir / backup_name, 0o600)
        entries.append({
            "path": rel,
            "existed": old is not None,
            "old_sha256": _sha_or_none(old),
            "new_sha256": _sha_or_none(data),
            "mode": mode,
            "backup": backup_name,
        })
    journal = {"id": txn_id, "state": "applying", "created_at": time.time(), "entries": entries}
    jpath = tdir / "journal.json"
    python_pack.atomic_write(jpath, (json.dumps(journal, indent=2, sort_keys=True) + "\n").encode())
    try:
        for rel, data in writes:
            p = root / rel
            if data is None:
                if p.exists():
                    p.unlink()
            else:
                p.parent.mkdir(parents=True, exist_ok=True)
                python_pack.atomic_write(p, data)
        for entry in entries:
            p = root / entry["path"]
            new_sha = entry["new_sha256"]
            if new_sha is None:
                if p.exists():
                    raise UpstreamError("delete verification failed (still exists): %s" % entry["path"])
            elif not p.is_file() or sha256_bytes(p.read_bytes()) != new_sha:
                raise UpstreamError("applied file verification failed: %s" % entry["path"])
    except BaseException as exc:
        errs = []
        for entry in entries:
            if entry["existed"] or (root / entry["path"]).exists():
                errs.extend(_restore_entry(root, tdir, entry))
        if errs:
            raise UpstreamError("apply failed AND rollback incomplete (%s): %s" % ("; ".join(errs), exc)) from exc
        shutil.rmtree(tdir, ignore_errors=True)
        raise UpstreamError("apply failed; workspace restored and verified: %s" % exc) from exc
    journal["state"] = "committed"
    python_pack.atomic_write(jpath, (json.dumps(journal, indent=2, sort_keys=True) + "\n").encode())
    shutil.rmtree(tdir, ignore_errors=True)
    return txn_id


def status(root: Path, repo_arg=None, report_path=None):
    """Read-only latest-main check + classification/dry-run summary (no workspace writes)."""
    report = {
        "ok": False, "command": "status", "old_commit": None, "latest_commit": None,
        "up_to_date": False, "update_available": False, "changed": [], "categories": {},
        "blockers": [], "errors": [], "patches": [], "actions": [], "message": "",
    }
    try:
        lock = load_lock(root)
        report["old_commit"] = lock.get("upstream", {}).get("verified_commit")
    except Exception as exc:
        report["errors"].append(str(exc))
        report["message"] = "failed: %s" % exc
        _write_report(root, "upstream-status.json", report, report_path)
        return report
    try:
        latest = resolve_latest_main(root, repo_arg)
    except Exception as exc:
        report["errors"].append(str(exc))
        report["message"] = "network/remote failure: latest upstream main unavailable (NOT up to date)"
        _write_report(root, "upstream-status.json", report, report_path)
        return report
    report["latest_commit"] = latest
    if latest == report["old_commit"]:
        report["ok"] = True
        report["up_to_date"] = True
        report["message"] = "up to date with locked upstream commit"
        _write_report(root, "upstream-status.json", report, report_path)
        return report
    plan = sync(root, repo_arg=repo_arg, commit=latest, dry_run=True,
                report_path=str(root / ".build" / "reports" / "upstream-status-plan.json"), recover=False)
    report["update_available"] = bool(plan.get("target_commit") and plan.get("target_commit") != report["old_commit"])
    for key in ("changed", "categories", "blockers", "errors", "patches", "actions", "skipped"):
        report[key] = plan.get(key, [])
    report["ok"] = bool(plan.get("ok"))
    report["message"] = ("update available: %d changed path(s), %d blocker(s)" % (
        len(report["changed"]), len(report["blockers"])) if report["update_available"] else
        plan.get("message", "unable to classify latest upstream commit"))
    _write_report(root, "upstream-status.json", report, report_path)
    return report


def sync(root: Path, repo_arg=None, commit=None, dry_run=False, report_path=None, recover=True):
    report = {
        "ok": False,
        "dry_run": bool(dry_run),
        "old_commit": None,
        "target_commit": None,
        "changed": [],
        "categories": {},
        "actions": [],
        "skipped": [],
        "blockers": [],
        "patches": [],
        "errors": [],
    }
    try:
        lock = load_lock(root)
        old_commit = lock.get("upstream", {}).get("verified_commit")
        report["old_commit"] = old_commit
        if recover:
            rec = recover_transactions(root)
            report["recovery"] = rec
            for conflict in rec.get("conflicts", []):
                report["blockers"].append({
                    "category": "interrupted_transaction", "path": conflict.get("path", ""),
                    "reason": "interrupted transaction %s cannot roll back safely: %s" % (
                        conflict.get("transaction", "?"), conflict.get("reason", ""))})
            for err in rec.get("errors", []):
                report["blockers"].append({
                    "category": "interrupted_transaction", "path": "",
                    "reason": "interrupted transaction recovery error: %s" % err})
            if report["blockers"]:
                report["message"] = "aborted: interrupted transaction requires manual recovery"
                _write_report(root, "upstream-sync.json", report, report_path)
                return report
        if commit:
            target_ref = commit
        elif dry_run:
            try:
                target_ref = resolve_latest_main(root, repo_arg)
                report["resolved_latest"] = target_ref
            except Exception as exc:
                report["errors"].append(str(exc))
                report["message"] = "failed to resolve latest upstream main: %s" % exc
                _write_report(root, "upstream-sync.json", report, report_path)
                return report
        else:
            report["blockers"].append({
                "category": "target_commit", "path": LOCK_REL,
                "reason": "write sync requires explicit --commit SHA (refusing implicit target)"})
            report["message"] = "aborted: explicit --commit SHA required for write sync"
            _write_report(root, "upstream-sync.json", report, report_path)
            return report
        new_commit, repo = ensure_commit(root, target_ref, repo_arg)
        report["target_commit"] = new_commit
        if new_commit == old_commit:
            report["ok"] = True
            report["up_to_date"] = True
            report["message"] = "already at locked upstream commit"
            _write_report(root, "upstream-sync.json", report, report_path)
            return report
        tree_old = ls_tree(repo, old_commit)
        tree_new = ls_tree(repo, new_commit)
        changed = diff_trees(tree_old, tree_new)
        report["changed"] = changed
        if not changed:
            report["ok"] = True
            report["message"] = "no tree differences"
            _write_report(root, "upstream-sync.json", report, report_path)
            return report
        gradle = python_pack.parse_gradle(root)
        patterns = gradle["patterns"]
        target_patches = {p.get("target") for p in lock.get("patches", [])}
        dirty_git = _git_dirty_paths(root)
        report["git_dirty_protection"] = sorted(dirty_git)
        if LOCK_REL in dirty_git:
            report["blockers"].append({
                "category": "local_modification", "path": LOCK_REL,
                "reason": "lock file has staged/uncommitted git changes (%s)" % dirty_git[LOCK_REL]})
        for pe in lock.get("patches", []):
            prel = pe.get("path", "")
            if prel in dirty_git:
                report["blockers"].append({
                    "category": "local_modification", "path": prel,
                    "reason": "patch file has staged/uncommitted git changes (%s)" % dirty_git[prel]})
        try:
            shared_old, _explicit_old = shared_files_at(repo, tree_old, patterns)
            shared_target, explicit_target = shared_files_at(repo, tree_new, patterns)
            # Deletions/renames inside the wildcard scope name the OLD path,
            # which is not in the target tree; accept paths managed on either side.
            shared_paths = set(shared_target.values()) | set(shared_old.values())
        except UpstreamError as exc:
            report["blockers"].append({"category": "shared_python", "path": "app/", "reason": str(exc)})
            shared_paths = set()
            explicit_target = set()
            shared_target = {}
        # Target Gradle rule/dependency validation.
        target_gradle_bytes = read_tree_file(repo, tree_new, "android/app/build.gradle.kts")
        if target_gradle_bytes is not None:
            try:
                target_gradle = python_pack.parse_gradle_text(target_gradle_bytes.decode("utf-8"))
                target_deps = target_gradle["installDependencies"]
                if target_deps != lock.get("python", {}).get("dependencies", {}):
                    report["blockers"].append({
                        "category": "python_dependencies", "path": "android/app/build.gradle.kts",
                        "reason": "upstream Python dependencies changed to %s; review/update lock/packager first"
                                  % target_deps})
                if target_gradle["patterns"] != patterns:
                    report["blockers"].append({
                        "category": "build_script", "path": "android/app/build.gradle.kts",
                        "reason": "upstream syncPythonCore rule changed; update packer mapping manually"})
            except Exception as exc:
                report["blockers"].append({
                    "category": "build_script", "path": "android/app/build.gradle.kts",
                    "reason": "upstream Gradle syncPythonCore rule malformed: %s" % exc})
        # Build planned mutations.
        mutations = {}  # rel -> bytes or None
        for entry in changed:
            ops = []
            if entry["status"] == "R":
                ops = [("delete", entry["old"], entry["old_sha"]),
                       ("add", entry["new"], entry["new_sha"])]
            elif entry["status"] == "A":
                ops = [("add", entry["new"], entry["new_sha"])]
            elif entry["status"] == "D":
                ops = [("delete", entry["old"], entry["old_sha"])]
            else:
                ops = [("modify", entry["new"], entry["new_sha"])]
            for op, path, blob_sha in ops:
                cat = classify(path, shared_paths, target_patches)
                report["categories"][cat] = report["categories"].get(cat, 0) + 1
                if cat in ("ohos_patch_hit",):
                    continue
                if cat in ("license", "unknown", "go_protocol", "go_dependencies_toolchain",
                           "python_dependencies"):
                    report["blockers"].append({
                        "category": cat, "path": path, "status": op,
                        "reason": "change requires manual review/merge; not auto-applied"})
                    continue
                if cat in ("ohos_protected", "android_desktop_ui_reference", "build_script"):
                    report["skipped"].append({"category": cat, "path": path, "status": op})
                    continue
                if cat not in ("shared_python", "android_bridge", "go_provider_logic"):
                    report["blockers"].append({
                        "category": "unknown", "path": path, "status": op,
                        "reason": "unclassified change"})
                    continue
                # Deletion validation for shared files.
                target_entry = tree_new.get(path) if op != "delete" else None
                if op == "delete" and cat == "shared_python":
                    rel = path[len("app/"):] if path.startswith("app/") else path
                    if rel in explicit_target:
                        report["blockers"].append({
                            "category": "shared_python", "path": path, "status": op,
                            "reason": "upstream removed Gradle-declared required shared file"})
                        continue
                baseline_hash = lock.get("upstream", {}).get("baseline_hashes", {}).get(path)
                problem = _path_problem(root, path)
                ws_path = root / path
                ws_exists = ws_path.is_file() and not ws_path.is_symlink()
                ws_bytes = ws_path.read_bytes() if ws_exists else None
                target_bytes = read_tree_file(repo, tree_new, path) if target_entry else None
                target_valid = target_entry is not None and not target_entry["symlink"]
                if problem:
                    report["blockers"].append({
                        "category": "path_conflict" if "type conflict" in problem or "symlink" in problem
                        else "local_modification", "path": path, "status": op, "reason": problem})
                    continue
                if path in dirty_git:
                    report["blockers"].append({
                        "category": "local_modification", "path": path, "status": op,
                        "reason": "managed path has staged/uncommitted/deleted/renamed/untracked git change (%s)"
                                  % dirty_git[path]})
                    continue
                # Unified local modification protection (including locally deleted baseline files).
                if baseline_hash is not None:
                    if ws_exists:
                        if sha256_bytes(ws_bytes) != baseline_hash:
                            if target_bytes is not None and ws_bytes == target_bytes:
                                continue
                            report["blockers"].append({
                                "category": "local_modification", "path": path, "status": op,
                                "reason": "workspace file has unexpected local modifications"})
                            continue
                    elif target_bytes is not None:
                        report["blockers"].append({
                            "category": "local_modification", "path": path, "status": op,
                            "reason": "workspace file was locally deleted (refusing to recreate it)"})
                        continue
                elif ws_exists:
                    if target_bytes is not None and ws_bytes == target_bytes:
                        continue
                    report["blockers"].append({
                        "category": "local_modification", "path": path, "status": op,
                        "reason": "untracked/extra workspace file would be overwritten or deleted"})
                    continue
                if target_bytes is None:
                    # Allowed deletion of a baseline file (workspace content checked above).
                    if ws_exists:
                        mutations[path] = None
                        report["actions"].append({"action": "delete", "path": path, "category": cat})
                    continue
                if not target_valid:
                    report["blockers"].append({
                        "category": "path_conflict", "path": path, "status": op,
                        "reason": "upstream target is a symlink or unsupported object"})
                    continue
                if ws_bytes != target_bytes:
                    mutations[path] = target_bytes
                    report["actions"].append({
                        "action": "add" if not ws_exists else "modify",
                        "path": path, "category": cat})
        # Patch handling.
        new_patches = []
        patch_mutations = {}
        for pe in lock.get("patches", []):
            rel = pe.get("target")
            prel = pe.get("path", "")
            rel_path = root / prel
            pbytes = rel_path.read_bytes() if rel_path.is_file() else b""
            pproblem = _path_problem(root, prel)
            if pproblem or not rel_path.is_file():
                report["blockers"].append({
                    "category": "local_modification", "path": prel,
                    "reason": "patch file missing or unsafe: %s" % (pproblem or "missing")})
                continue
            if sha256_bytes(pbytes) != pe.get("sha256"):
                report["blockers"].append({
                    "category": "local_modification", "path": prel,
                    "reason": "patch file differs from locked sha256 (local modification protection)"})
                continue
            if rel in dirty_git:
                report["blockers"].append({
                    "category": "local_modification", "path": rel,
                    "reason": "patched target has staged/uncommitted git changes (%s)" % dirty_git[rel]})
                continue
            touched = any(c.get("old") == rel or c.get("new") == rel for c in changed)
            if not touched:
                new_patches.append(dict(pe))
                continue
            target_entry = tree_new.get(rel)
            if target_entry is None or target_entry["symlink"]:
                report["blockers"].append({
                    "category": "patch_conflict", "path": rel,
                    "reason": "patched target removed or became symlink upstream"})
                continue
            base_new = read_blob(repo, tree_new[rel]["sha"])
            old_base = read_tree_file(repo, tree_old, rel) if rel in tree_old else None
            if old_base is not None:
                try:
                    old_expected = apply_patch_to_content(pbytes, rel, old_base)
                except PatchConflict as exc:
                    report["blockers"].append({
                        "category": "patch_conflict", "path": rel,
                        "reason": "existing patch does not replay on old baseline: %s" % exc})
                    continue
                ws_path = root / rel
                if ws_path.is_file():
                    ws_bytes = ws_path.read_bytes()
                    if ws_bytes != old_expected and ws_bytes != base_new:
                        # It might already equal the new patched result; checked below.
                        pass
            try:
                result_new = apply_patch_to_content(pbytes, rel, base_new)
            except PatchConflict as exc:
                report["blockers"].append({
                    "category": "patch_conflict", "path": rel,
                    "reason": "patch failed on updated upstream baseline: %s" % exc})
                continue
            # Ensure this is the only local modification on the target.
            if old_base is not None:
                old_expected = apply_patch_to_content(pbytes, rel, old_base)
                ws_path = root / rel
                ws_bytes = ws_path.read_bytes() if ws_path.is_file() else None
                if ws_bytes != old_expected and ws_bytes != result_new:
                    report["blockers"].append({
                        "category": "local_modification", "path": rel,
                        "reason": "patched target has additional unexpected local changes"})
                    continue
            new_patch_bytes = make_git_patch(rel, base_new, result_new)
            try:
                if apply_patch_to_content(new_patch_bytes, rel, base_new) != result_new:
                    raise UpstreamError("regenerated patch verification failed")
            except Exception as exc:
                report["blockers"].append({
                    "category": "patch_conflict", "path": rel,
                    "reason": "regenerated patch verification failed: %s" % exc})
                continue
            new_pe = dict(pe)
            new_pe["sha256"] = sha256_bytes(new_patch_bytes)
            new_pe["base_commit"] = new_commit
            if new_patch_bytes != pbytes:
                new_pe["version"] = int(pe.get("version", 1)) + 1
            new_patches.append(new_pe)
            patch_mutations[pe.get("path")] = new_patch_bytes
            ws_path = root / rel
            if not ws_path.is_file() or ws_path.read_bytes() != result_new:
                mutations[rel] = result_new
                report["actions"].append({"action": "patch", "path": rel,
                                          "category": "ohos_patch_hit"})
            report["patches"].append({"target": rel, "path": pe.get("path"),
                                      "version": new_pe.get("version"),
                                      "sha256": new_pe["sha256"]})
        if report["blockers"]:
            report["ok"] = False
            report["message"] = "aborted: %d blocker(s); no files changed" % len(report["blockers"])
            _write_report(root, "upstream-sync.json", report, report_path)
            return report
        # Stage lock update (managed baseline reflects target commit).
        try:
            new_baseline, _ = build_baseline_hashes(repo, tree_new, patterns)
        except Exception as exc:
            report["blockers"].append({"category": "baseline", "path": "", "reason": str(exc)})
            report["ok"] = False
            _write_report(root, "upstream-sync.json", report, report_path)
            return report
        new_lock = json.loads(json.dumps(lock))
        new_lock["upstream"]["verified_commit"] = new_commit
        new_lock["upstream"]["baseline_hashes"] = new_baseline
        new_lock["patches"] = new_patches
        lock_bytes = lock_json_bytes(new_lock)
        # Shared preflight: identical for dry-run and write.
        for rel, payload in mutations.items():
            if payload is not None and rel.endswith(".py") and (
                    rel.startswith("app/") or rel.startswith("android/app/src/main/python/")
                    or rel.startswith("python/")):
                try:
                    python_pack.check_python_target(payload, rel)
                except python_pack.PackError as exc:
                    report["blockers"].append({
                        "category": "syntax", "path": rel, "reason": str(exc)})
        for rel in list(mutations) + list(patch_mutations) + [LOCK_REL]:
            problem = _path_problem(root, rel)
            if problem:
                report["blockers"].append({"category": "path_conflict", "path": rel, "reason": problem})
        try:
            local_gradle = python_pack.parse_gradle(root)
            if local_gradle["installDependencies"] != lock.get("python", {}).get("dependencies", {}):
                report["blockers"].append({
                    "category": "python_dependencies", "path": python_pack.GRADLE_REL,
                    "reason": "local Gradle Python dependencies %s differ from lock %s" % (
                        local_gradle["installDependencies"], lock.get("python", {}).get("dependencies", {}))})
        except Exception as exc:
            report["blockers"].append({
                "category": "python_dependencies", "path": python_pack.GRADLE_REL,
                "reason": "cannot validate Gradle Python dependencies: %s" % exc})
        if report["blockers"]:
            report["ok"] = False
            report["message"] = "aborted: %d preflight blocker(s) (dry-run reports identical blockers); no files changed" % len(report["blockers"])
            _write_report(root, "upstream-sync.json", report, report_path)
            return report
        if not dry_run:
            writes = [(rel, payload) for rel, payload in sorted(mutations.items()) if payload is not None]
            writes = [(rel, payload) for rel, payload in writes]
            deletes = [rel for rel, payload in sorted(mutations.items()) if payload is None]
            # Pre-delete validation: deletions need an explicit journal entry too.
            if deletes:
                writes.extend((rel, None) for rel in deletes)
            writes.extend((rel, payload) for rel, payload in sorted(patch_mutations.items()))
            writes.append((LOCK_REL, lock_bytes))
            # apply_transaction accepts only bytes; handle deletions via tombstones in journal.
            try:
                txn_id = apply_transaction(root, writes)
                report["transaction"] = txn_id
            except Exception as exc:
                report["ok"] = False
                report["errors"].append(str(exc))
                if "rollback incomplete" in str(exc):
                    report["message"] = "apply failed AND rollback incomplete: %s" % exc
                else:
                    report["message"] = "apply failed; workspace restored and verified: %s" % exc
                _write_report(root, "upstream-sync.json", report, report_path)
                return report
        report["ok"] = True
        report["dry_run"] = bool(dry_run)
        report["message"] = ("dry-run: %d planned action(s)" % len(report["actions"])
                             if dry_run else "synced %d managed file(s)" % len(mutations))
        _write_report(root, "upstream-sync.json", report, report_path)
        return report
    except Exception as exc:
        report["errors"].append(str(exc))
        report["message"] = "failed: %s" % exc
        try:
            _write_report(root, "upstream-sync.json", report, report_path)
        except Exception:
            pass
        return report


def cmd_lock(root: Path, repo_arg, commit, python_version=None,
             ohos_go_version="1.26.5", host_go_version="1.27.5"):
    full_commit, repo = ensure_commit(root, commit, repo_arg)
    tree = ls_tree(repo, full_commit)
    gradle = python_pack.parse_gradle(root)
    baseline, shared = build_baseline_hashes(repo, tree, gradle["patterns"])
    existing = load_lock(root, required=False)
    if existing:
        ex_commit = existing.get("upstream", {}).get("verified_commit")
        ex_repo_arg = repo_arg
        if ex_repo_arg is None and ex_commit:
            try:
                _, ex_repo_arg = ensure_commit(root, ex_commit, None)
            except UpstreamError:
                ex_repo_arg = None
    go_mod = root / "pan" / "go.mod"
    if not go_mod.is_file():
        raise UpstreamError("missing pan/go.mod")
    if "pan/go.mod" in baseline and sha256_bytes(go_mod.read_bytes()) != baseline["pan/go.mod"]:
        raise UpstreamError("pan/go.mod is locally modified; restore baseline before regenerating lock")
    from pan_build_cache import parse_go_directive
    go_directive, _ = parse_go_directive(go_mod)
    if not go_directive:
        raise UpstreamError("cannot parse go directive in pan/go.mod")
    module = None
    for line in go_mod.read_text(encoding="utf-8").splitlines():
        if line.startswith("module "):
            module = line.split(None, 1)[1].strip()
            break
    ex_go = existing.get("go", {}) if existing else {}
    compat = ex_go.get("compat") or {
        "max_validated_upstream_go": go_directive,
        "rewrite_go_mod_to": "1.26.0",
        "rewrite_vendor_go_to": "1.26.0",
        "scope": "OHOS go1.26.5 isolated vendor copy only; upstream pan/go.mod and go.sum stay untouched",
    }
    py_ver = python_version or (existing or {}).get("python", {}).get("target") or "3.12.16"
    patches = []
    existing_map = {p.get("id"): p for p in (existing or {}).get("patches", [])}
    for spec in DEFAULT_PATCHES:
        target = spec["target"]
        target_tree = tree.get(target)
        if target_tree is None:
            raise UpstreamError("patch target missing from upstream commit: %s" % target)
        base = read_blob(repo, target_tree["sha"])
        work_path = root / target
        if not work_path.is_file():
            raise UpstreamError("patch target missing from workspace: %s" % target)
        work = work_path.read_bytes()
        pbytes = make_git_patch(target, base, work)
        if apply_patch_to_content(pbytes, target, base) != work:
            raise UpstreamError("patch replay verification failed for %s" % target)
        old = existing_map.get(spec["id"], {})
        patch_path = root / spec["path"]
        atomic_write(patch_path, pbytes)
        patches.append({
            "id": spec["id"],
            "path": spec["path"],
            "target": target,
            "version": int(old.get("version", 1)),
            "sha256": sha256_bytes(pbytes),
            "base_commit": full_commit,
        })
    lock = {
        "schema": SCHEMA,
        "upstream": {
            "repo": REPO_URL,
            "verified_commit": full_commit,
            "managed_scopes": {
                "shared_python": "app/ files matched by Gradle syncPythonCore include(...)",
                "android_bridge": "android/app/src/main/python/**",
                "go_sources": "pan/** (Go provider/protocol/deps classified separately; ohos files protected)",
            },
            "gradle_rule_file": python_pack.GRADLE_REL,
            "baseline_hashes": baseline,
        },
        "python": {
            "target": py_ver,
            "dependencies": gradle["installDependencies"],
            "gradle_source": python_pack.GRADLE_REL,
            "shared_root": "app/",
            "bridge_dir": "android/app/src/main/python/",
            "ohos_python_dir": "python/",
            "zip": python_pack.ZIP_REL,
            "managed_manifest_entry": python_pack.MANIFEST,
        },
        "go": {
            "module": module,
            "upstream_go_directive": go_directive,
            "ohos_toolchain": "go%s (ohos-go-1.26.5)" % ohos_go_version,
            "host_toolchain": "go%s" % host_go_version,
            "compat": compat,
            "vendor_policy": "isolated copy built via host `go mod vendor`; upstream go.mod/go.sum untouched",
        },
        "patches": patches,
        "protected": PROTECTED_LIST,
    }
    atomic_write(root / LOCK_REL, lock_json_bytes(lock))
    return {
        "ok": True,
        "verified_commit": full_commit,
        "baseline_files": len(baseline),
        "patches": len(patches),
        "lock": LOCK_REL,
    }


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", default=str(ROOT))
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("check", "verify"):
        p = sub.add_parser(name)
        p.add_argument("--upstream-repo")
        p.add_argument("--report")
        if name == "verify":
            p.add_argument("--hap")
    p_status = sub.add_parser("status")
    p_status.add_argument("--upstream-repo")
    p_status.add_argument("--report")
    p_status.add_argument("--json", action="store_true")
    p_sync = sub.add_parser("sync")
    p_sync.add_argument("--dry-run", action="store_true")
    p_sync.add_argument("--commit")
    p_sync.add_argument("--upstream-repo")
    p_sync.add_argument("--report")
    p_lock = sub.add_parser("lock")
    p_lock.add_argument("--commit", required=True)
    p_lock.add_argument("--upstream-repo")
    p_lock.add_argument("--python-version")
    p_lock.add_argument("--ohos-go-version", default="1.26.5")
    p_lock.add_argument("--host-go-version", default="1.27.5")
    args = ap.parse_args(argv)
    root = Path(args.root).resolve()
    if args.cmd in ("check", "verify"):
        report = check_report(root, args.upstream_repo, verify=(args.cmd == "verify"),
                              hap=getattr(args, "hap", None))
        path = _write_report(root, "upstream-%s.json" % args.cmd, report, args.report)
        if report["ok"]:
            extra = ""
            if args.cmd == "verify":
                extra = " zip_rev=%s" % report.get("python", {}).get("rev", "?")
                if args.hap:
                    extra += " hap_rev=%s" % report.get("hap", {}).get("rev", "?")
            print("OK: %s commit=%s baseline_files=%s patches=%s%s report=%s" % (
                args.cmd, report.get("upstream_commit", "?")[:12],
                report.get("baseline_files", 0), report.get("patches", 0), extra, path))
            return 0
        print("FAIL: %s; report=%s" % (report["errors"][0] if report["errors"] else "failed", path))
        return 1
    if args.cmd == "status":
        report = status(root, args.upstream_repo, args.report)
        path = Path(args.report) if args.report else root / ".build/reports/upstream-status.json"
        if report.get("latest_commit") is None:
            err = report["errors"][0] if report.get("errors") else "latest upstream main unavailable"
            print("FAIL: %s; report=%s" % (err, path))
            return 1
        if args.json:
            print(json.dumps(report, ensure_ascii=False, sort_keys=True))
            return 0
        if report.get("up_to_date"):
            print("OK: up to date locked=%s latest=%s report=%s" % (
                (report.get("old_commit") or "?")[:12], report["latest_commit"][:12], path))
            return 0
        print("UPDATE: locked=%s latest=%s changed=%d blockers=%d report=%s" % (
            (report.get("old_commit") or "?")[:12], report["latest_commit"][:12],
            len(report.get("changed", [])), len(report.get("blockers", [])), path))
        for cat, n in sorted(report.get("categories", {}).items()):
            print("  category %s=%d" % (cat, n))
        for b in report.get("blockers", [])[:10]:
            print("  blocker %s %s: %s" % (b.get("category"), b.get("path"), b.get("reason")))
        return 0
    if args.cmd == "sync":
        report = sync(root, args.upstream_repo, args.commit, args.dry_run, args.report)
        path = Path(args.report) if args.report else root / ".build/reports/upstream-sync.json"
        if report["ok"]:
            print("OK: %s old=%s target=%s actions=%d skipped=%d report=%s" % (
                "sync --dry-run" if report["dry_run"] else "sync",
                (report.get("old_commit") or "?")[:12],
                (report.get("target_commit") or "?")[:12],
                len(report.get("actions", [])), len(report.get("skipped", [])), path))
            return 0
        blocker = report["blockers"][0] if report.get("blockers") else None
        if blocker:
            print("FAIL: sync blocked (%s) %s: %s; report=%s" % (
                blocker.get("category"), blocker.get("path"), blocker.get("reason"), path))
        else:
            print("FAIL: sync %s; report=%s" % (report.get("message", "failed"), path))
        return 1
    if args.cmd == "lock":
        try:
            res = cmd_lock(root, args.upstream_repo, args.commit, args.python_version,
                           args.ohos_go_version, args.host_go_version)
        except Exception as exc:
            print("FAIL: %s" % exc)
            return 1
        print("OK: lock commit=%s baseline_files=%d patches=%d" % (
            res["verified_commit"][:12], res["baseline_files"], res["patches"]))
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
