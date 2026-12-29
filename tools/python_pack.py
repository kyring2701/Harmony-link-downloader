#!/usr/bin/env python3
"""Deterministic HarmonyOS python312.zip packer.

Reads the upstream Gradle ``syncPythonCore`` rule statically (never executes
Gradle), collects the shared app sources, Android Python bridge, OHOS Python
sources, fonts/resources and generated ``app/_bundled.py``, validates target
Python syntax and dependency versions, then atomically updates only managed ZIP
entries.  Unmanaged runtime/third-party entries are preserved byte-for-byte.
"""
from __future__ import annotations

import argparse
import ast
import hashlib
import io
import json
import os
import re
import sys
import tempfile
import tokenize
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parent.parent
SITE = "lib/python3.12/site-packages/"
MANIFEST = SITE + ".ohos_managed.json"
ZIP_REL = "entry/src/main/resources/rawfile/python312.zip"
REV_TXT_REL = "entry/src/main/resources/rawfile/python_rev.txt"
REV_ETS_REL = "entry/src/main/ets/generated/PythonRev.ets"
GRADLE_REL = "android/app/build.gradle.kts"
LOCK_REL = "upstream.lock.json"


class PackError(Exception):
    pass


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def atomic_write(path: Path, data: bytes) -> None:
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


def _inside(root: Path, path: Path) -> bool:
    try:
        root_s = str(root.resolve())
        p_s = str(path.resolve())
        return os.path.commonpath([root_s, p_s]) == root_s
    except ValueError:
        return False


def parse_gradle_text(text: str):
    a = text.find("val syncPythonCore")
    if a < 0:
        raise PackError("Gradle syncPythonCore task not found")
    b = text.find('tasks.named("preBuild")', a)
    if b < 0:
        b = len(text)
    block = text[a:b]
    if 'from(rootProject.file("../app"))' not in block:
        raise PackError("syncPythonCore source root is not ../app")
    m = re.search(r"include\s*\(([^)]*)\)", block, re.S)
    if not m:
        raise PackError("syncPythonCore include(...) rule not found")
    raw = m.group(1)
    if not re.search(r'"(?:[^"\\]|\\.)*"(?:\s*,\s*"(?:[^"\\]|\\.)*")*\s*,?\s*$', raw.strip()):
        raise PackError("unsupported or malformed syncPythonCore include(...) rule")
    items = re.findall(r'"([^"]*)"', raw)
    if not items:
        raise PackError("empty syncPythonCore include manifest")
    for item in items:
        if not item or "\\" in item or item.startswith("/"):
            raise PackError("invalid syncPythonCore include path: %r" % item)
        p = PurePosixPath(item)
        if ".." in p.parts or "." in p.parts:
            raise PackError("path traversal in syncPythonCore include: %r" % item)
        if "*" in item:
            parts = item.split("/")
            if any("*" in part for part in parts[:-1]) or "*" not in parts[-1] or "?" in item or "[" in item:
                raise PackError("unsupported wildcard in syncPythonCore include: %r" % item)
    if not any(i.endswith(".py") for i in items):
        raise PackError("syncPythonCore include has no Python files")
    def version(name: str) -> str:
        mm = re.search(r"val\s+" + re.escape(name) + r'\s*=\s*"([^"]+)"', text)
        if not mm or not mm.group(1).strip():
            raise PackError("Gradle %s declaration missing" % name)
        return mm.group(1).strip()
    install_deps = {}
    for name, ver in re.findall(r'install\("([A-Za-z0-9_.\-]+)==([^"\s]+)"\)', text):
        if ver.startswith("$"):
            var = ver[1:].strip("{}")
            mm = re.search(r"val\s+" + re.escape(var) + r'\s*=\s*"([^"]+)"', text)
            if not mm or not mm.group(1).strip():
                raise PackError("unresolved Gradle install() version variable: %s" % ver)
            ver = mm.group(1).strip()
        if name in install_deps and install_deps[name] != ver:
            raise PackError("conflicting Gradle install() versions for %s" % name)
        install_deps[name] = ver
    for required in ("yt-dlp", "yt-dlp-ejs", "requests", "segno", "mutagen"):
        if required not in install_deps:
            raise PackError("Gradle install() dependency declaration missing: %s" % required)
    return {
        "patterns": items,
        "ytDlpVersion": version("ytDlpVersion"),
        "ytDlpEjsVersion": version("ytDlpEjsVersion"),
        "installDependencies": install_deps,
    }


def parse_gradle(root: Path):
    path = root / GRADLE_REL
    if not path.is_file():
        raise PackError("missing Gradle build file: %s" % GRADLE_REL)
    try:
        return parse_gradle_text(path.read_text(encoding="utf-8"))
    except UnicodeDecodeError as exc:
        raise PackError("Gradle build file is not UTF-8: %s" % exc)


def resolve_shared(app_root: Path, patterns):
    if not app_root.is_dir():
        raise PackError("missing shared app directory: app/")
    explicit = []
    files = {}
    for pattern in patterns:
        if "*" in pattern:
            matches = sorted(p for p in app_root.glob(pattern) if p.is_file())
            if not matches:
                raise PackError("Gradle wildcard matched no files: app/%s" % pattern)
            for p in matches:
                if not _inside(app_root, p):
                    raise PackError("shared source escapes app/: %s" % p)
                rel = p.relative_to(app_root).as_posix()
                files[rel] = p
        else:
            p = app_root / pattern
            if not p.is_file():
                raise PackError("required shared file missing: app/%s" % pattern)
            if not _inside(app_root, p):
                raise PackError("shared source escapes app/: %s" % p)
            explicit.append(pattern)
            files.setdefault(pattern, p)
    if not files:
        raise PackError("empty resolved shared Python manifest")
    return files, explicit


def _mask_strings(src: str) -> str:
    toks = list(tokenize.generate_tokens(io.StringIO(src).readline))
    out = []
    for tok in toks:
        if tok.type == tokenize.STRING:
            out.append((tok.type, '""' + "\n" * tok.string.count("\n")))
        else:
            out.append((tok.type, tok.string))
    return tokenize.untokenize(out)


def check_python_target(data: bytes, filename: str, target=(3, 12)) -> None:
    """Syntax check for the target CPython major.minor.

    On hosts >= target use ast.parse(feature_version=target).  Older hosts parse
    all non-string syntax (conservative) and mask string literals so PEP 701
    f-strings valid on 3.12 are not rejected by a Python 3.9 host tokenizer.
    """
    try:
        src = data.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise PackError("Python source is not UTF-8: %s (%s)" % (filename, exc))
    if "\x00" in src:
        raise PackError("Python source contains NUL byte: %s" % filename)
    host = sys.version_info[:2]
    if host >= target:
        try:
            ast.parse(src, filename=filename, feature_version=target)
        except SyntaxError as exc:
            raise PackError("Python %d.%d syntax error in %s:%s: %s" % (
                target[0], target[1], filename, exc.lineno, exc.msg))
        return
    try:
        ast.parse(src, filename=filename, feature_version=host)
        return
    except SyntaxError as first:
        try:
            ast.parse(_mask_strings(src), filename=filename, feature_version=host)
            return
        except (SyntaxError, tokenize.TokenError, IndentationError):
            raise PackError("Python %d.%d syntax incompatible in %s:%s: %s" % (
                target[0], target[1], filename, first.lineno, first.msg))


def load_lock(root: Path, required=True):
    path = root / LOCK_REL
    if not path.is_file():
        if required:
            raise PackError("missing upstream lock file: %s" % LOCK_REL)
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        raise PackError("invalid %s: %s" % (LOCK_REL, exc))
    if data.get("schema") != 1:
        raise PackError("unsupported upstream lock schema: %r" % data.get("schema"))
    return data


def collect_managed(root: Path, require_lock=True):
    gradle = parse_gradle(root)
    lock = load_lock(root, required=require_lock)
    if lock is not None:
        deps = lock.get("python", {}).get("dependencies", {})
        expected = gradle["installDependencies"]
        if deps != expected:
            raise PackError(
                "Python dependency version mismatch: gradle=%s lock=%s (refusing to fake dependency update)"
                % (expected, deps))
    shared_files, explicit = resolve_shared(root / "app", gradle["patterns"])
    desired = {}
    sources = {}

    def add(dest, path, display=None):
        if dest in desired:
            raise PackError("managed ZIP destination collision: %s" % dest)
        if not _inside(root, path):
            raise PackError("managed source escapes repo: %s" % path)
        data = path.read_bytes()
        if dest.endswith(".py"):
            check_python_target(data, display or path.relative_to(root).as_posix())
        desired[dest] = data
        sources[dest] = path.relative_to(root).as_posix()

    for rel in sorted(shared_files):
        p = shared_files[rel]
        dest = SITE + "app/" + rel
        if p.is_symlink():
            raise PackError("shared source is a symlink: %s" % p)
        add(dest, p)

    # Upstream app/site_login.py exists in the shared source tree but is not yet
    # listed in android/app/build.gradle.kts include(...).  Ship it verbatim so
    # login metadata/status (runtime_caps, login_sites) uses the real upstream
    # contract; keep it optional for older upstream checkouts without the file.
    shared_login = root / "app" / "site_login.py"
    if shared_login.is_file():
        if shared_login.is_symlink():
            raise PackError("shared source is a symlink: app/site_login.py")
        add(SITE + "app/site_login.py", shared_login)

    bridge_root = root / "android" / "app" / "src" / "main" / "python"
    if not bridge_root.is_dir():
        raise PackError("missing Android Python bridge directory")
    bridge_files = sorted(p for p in bridge_root.rglob("*") if p.is_file())
    if not bridge_files:
        raise PackError("empty Android Python bridge directory")
    for p in bridge_files:
        if p.is_symlink() or not _inside(bridge_root, p):
            raise PackError("invalid bridge source: %s" % p)
        rel = p.relative_to(bridge_root).as_posix()
        if "__pycache__" in p.parts or p.suffix in (".pyc", ".pyo"):
            continue
        add(SITE + rel, p)

    ohos_root = root / "python"
    if not (ohos_root / "bridge.py").is_file():
        raise PackError("missing OHOS Python entry: python/bridge.py")
    for p in sorted(ohos_root.rglob("*.py")):
        if p.is_symlink() or not _inside(ohos_root, p) or not p.is_file():
            raise PackError("invalid OHOS Python source: %s" % p)
        rel = p.relative_to(ohos_root).as_posix()
        add(SITE + rel, p)

    bundled = "# generated by HarmonyOS build\nYTDLP = '%s'\nYTDLP_EJS = '%s'\n" % (
        gradle["ytDlpVersion"], gradle["ytDlpEjsVersion"])
    dest = SITE + "app/_bundled.py"
    if dest in desired:
        raise PackError("managed ZIP destination collision: %s" % dest)
    desired[dest] = bundled.encode("utf-8")
    sources[dest] = "generated:app/_bundled.py"
    # Sanity check generated source too.
    check_python_target(desired[dest], "app/_bundled.py")

    return desired, sources, gradle, lock


def _zip_load(path: Path):
    if not path.is_file():
        raise PackError("missing runtime zip: %s" % path)
    try:
        with zipfile.ZipFile(path, "r") as zf:
            infos = zf.infolist()
            names = [i.filename for i in infos]
            if len(names) != len(set(names)):
                raise PackError("runtime zip contains duplicate entries: %s" % path)
            bad = zf.testzip()
            if bad:
                raise PackError("runtime zip CRC failure at %s" % bad)
            data = {i.filename: zf.read(i.filename) for i in infos}
    except zipfile.BadZipFile as exc:
        raise PackError("invalid runtime zip %s: %s" % (path, exc))
    return infos, data


def _manifest_bytes(desired, target_python):
    entries = {name: sha256(payload) for name, payload in desired.items() if name != MANIFEST}
    obj = {
        "schema": 1,
        "target_python": target_python,
        "entries": entries,
    }
    return (json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")


def compute_plan(root: Path):
    desired, sources, gradle, lock = collect_managed(root)
    target_python = "3.12.16"
    if lock:
        target_python = lock.get("python", {}).get("target", target_python)
    manifest_payload = _manifest_bytes(desired, target_python)
    desired = dict(desired)
    desired[MANIFEST] = manifest_payload
    zip_path = root / ZIP_REL
    infos, data = _zip_load(zip_path)
    old_names = set()
    if MANIFEST in data:
        try:
            old = json.loads(data[MANIFEST].decode("utf-8"))
            old_names = set(old.get("entries", {}).keys())
        except Exception as exc:
            raise PackError("corrupt managed manifest in runtime zip: %s" % exc)
    stale = sorted(n for n in old_names if n not in desired)
    changed = bool(stale) or any(n not in data or data[n] != payload for n, payload in desired.items())
    return {
        "desired": desired,
        "sources": sources,
        "zip_path": zip_path,
        "infos": infos,
        "data": data,
        "stale": stale,
        "changed": changed,
        "target_python": target_python,
        "gradle": gradle,
        "lock": lock,
    }


def _write_zip(plan):
    zip_path = plan["zip_path"]
    desired = plan["desired"]
    stale = set(plan["stale"])
    infos = plan["infos"]
    data = plan["data"]
    unmanaged_before = {n: b for n, b in data.items() if n not in desired and n not in stale}
    tmp = zip_path.with_name(zip_path.name + ".tmp.%d" % os.getpid())
    try:
        with zipfile.ZipFile(tmp, "w") as zf:
            written = set()
            for old in infos:
                name = old.filename
                if name in stale:
                    continue
                if name in desired:
                    payload = desired[name]
                else:
                    payload = data[name]
                info = zipfile.ZipInfo(filename=name, date_time=old.date_time)
                info.compress_type = old.compress_type
                info.external_attr = old.external_attr
                info.internal_attr = old.internal_attr
                info.create_system = old.create_system
                info.comment = old.comment
                if old.extra:
                    info.extra = old.extra
                zf.writestr(info, payload)
                written.add(name)
            for name in sorted(desired):
                if name in written:
                    continue
                info = zipfile.ZipInfo(filename=name, date_time=(1980, 1, 1, 0, 0, 0))
                info.compress_type = zipfile.ZIP_DEFLATED
                info.external_attr = 0o600 << 16
                info.create_system = 3
                zf.writestr(info, desired[name])
                written.add(name)
        # Validate staged ZIP before replacing the live file.
        tmp_infos, tmp_data = _zip_load(tmp)
        names = [i.filename for i in tmp_infos]
        if len(names) != len(set(names)):
            raise PackError("staged zip has duplicate entries")
        for n, payload in desired.items():
            if tmp_data.get(n) != payload:
                raise PackError("staged zip verification failed for %s" % n)
        for n in stale:
            if n in tmp_data:
                raise PackError("staged zip still contains stale managed entry %s" % n)
        if set(n for n in tmp_data if n not in desired) != set(unmanaged_before):
            raise PackError("staged zip changed unmanaged entry names")
        for n, payload in unmanaged_before.items():
            if tmp_data[n] != payload:
                raise PackError("staged zip changed unmanaged entry %s" % n)
        os.replace(tmp, zip_path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def write_rev_files(root: Path, zip_path: Path):
    digest = sha256(zip_path.read_bytes())
    rev = "py-" + digest[:12]
    txt = (rev + "\n").encode("utf-8")
    ets = ("// Generated by tools/repack_python_zip.sh. Do not edit by hand.\n"
           "export const PY_REV: string = '%s';\n" % rev).encode("utf-8")
    p1 = root / REV_TXT_REL
    p2 = root / REV_ETS_REL
    changed = False
    if not p1.is_file() or p1.read_bytes() != txt:
        atomic_write(p1, txt)
        changed = True
    if not p2.is_file() or p2.read_bytes() != ets:
        atomic_write(p2, ets)
        changed = True
    return rev, changed


def pack(root: Path, check_only=False, force=False):
    plan = compute_plan(root)
    zip_path = plan["zip_path"]
    changed = plan["changed"] or force
    if changed and not check_only:
        _write_zip(plan)
    rev_expected = None
    if not plan["changed"]:
        rev_expected = "py-" + sha256(zip_path.read_bytes())[:12]
        if not check_only:
            write_rev_files(root, zip_path)
    elif check_only:
        return {
            "ok": False,
            "changed": True,
            "stale": plan["stale"],
            "rev": None,
            "message": "python312.zip is out of date",
        }
    else:
        rev, _ = write_rev_files(root, zip_path)
        rev_expected = rev
    if check_only:
        # Verify rev files too.
        cur_rev = None
        p1 = root / REV_TXT_REL
        if p1.is_file():
            cur_rev = p1.read_text(encoding="utf-8").strip()
        if cur_rev != rev_expected:
            return {"ok": False, "changed": True, "stale": [], "rev": cur_rev,
                    "message": "python rev file is out of date"}
        return {"ok": True, "changed": False, "stale": [], "rev": rev_expected,
                "message": "python312.zip up-to-date"}
    return {
        "ok": True,
        "changed": plan["changed"],
        "stale": plan["stale"],
        "rev": rev_expected,
        "message": ("python312.zip repacked" if plan["changed"] else "python312.zip up-to-date")
                   + " rev=%s" % rev_expected,
    }


def verify_zip(root: Path):
    errors = []
    try:
        plan = compute_plan(root)
    except PackError as exc:
        return {"ok": False, "errors": [str(exc)]}
    if plan["changed"]:
        if plan["stale"]:
            errors.append("zip contains stale managed entries: %s" % ", ".join(plan["stale"]))
        for name, payload in plan["desired"].items():
            old = plan["data"].get(name)
            if old is None:
                errors.append("zip missing managed entry: %s" % name)
            elif old != payload:
                errors.append("zip entry differs from source: %s" % name)
    zip_path = plan["zip_path"]
    rev = "py-" + sha256(zip_path.read_bytes())[:12]
    p1 = root / REV_TXT_REL
    p2 = root / REV_ETS_REL
    if not p1.is_file() or p1.read_text(encoding="utf-8").strip() != rev:
        errors.append("python_rev.txt does not match python312.zip")
    if not p2.is_file() or ("'%s'" % rev) not in p2.read_text(encoding="utf-8"):
        errors.append("PythonRev.ets does not match python312.zip")
    return {"ok": not errors, "errors": errors, "rev": rev, "changed": plan["changed"],
            "stale": plan["stale"]}


def verify_hap(root: Path, hap_path: Path):
    errors = []
    if not hap_path.is_file():
        return {"ok": False, "errors": ["missing HAP: %s" % hap_path]}
    try:
        plan = compute_plan(root)
    except PackError as exc:
        return {"ok": False, "errors": [str(exc)]}
    try:
        with zipfile.ZipFile(hap_path, "r") as hap:
            inner = hap.read("resources/rawfile/python312.zip")
            hap_rev = hap.read("resources/rawfile/python_rev.txt").decode("utf-8").strip()
    except Exception as exc:
        return {"ok": False, "errors": ["HAP python resource read failed: %s" % exc]}
    expected_rev = "py-" + sha256(inner)[:12]
    if hap_rev != expected_rev:
        errors.append("HAP python_rev.txt (%s) != inner zip rev (%s)" % (hap_rev, expected_rev))
    workspace_zip = plan["zip_path"]
    if workspace_zip.is_file():
        ws_bytes = workspace_zip.read_bytes()
        if inner != ws_bytes:
            errors.append("HAP python312.zip bytes differ from workspace rawfile zip")
    try:
        with zipfile.ZipFile(io.BytesIO(inner), "r") as zf:
            infos = zf.infolist()
            names = [i.filename for i in infos]
            if len(names) != len(set(names)):
                errors.append("HAP python312.zip has duplicate entries")
            data = {i.filename: zf.read(i.filename) for i in infos}
            if zf.testzip() is not None:
                errors.append("HAP python312.zip CRC failure")
    except Exception as exc:
        return {"ok": False, "errors": errors + ["HAP inner python zip invalid: %s" % exc]}
    desired = plan["desired"]
    for name, payload in desired.items():
        if data.get(name) != payload:
            errors.append("HAP python entry differs from target: %s" % name)
    for n in plan["stale"]:
        if n in data:
            errors.append("HAP python zip has stale managed entry: %s" % n)
    return {"ok": not errors, "errors": errors, "rev": hap_rev, "entries": len(data)}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", default=str(ROOT))
    ap.add_argument("--check", action="store_true", help="verify only, never write")
    ap.add_argument("--force", action="store_true", help="repack even when inputs unchanged")
    ap.add_argument("--hap", help="verify python resources inside a built HAP")
    args = ap.parse_args(argv)
    root = Path(args.root).resolve()
    try:
        if args.hap:
            res = verify_hap(root, Path(args.hap))
            if not res["ok"]:
                print("FAIL: " + "; ".join(res["errors"][:4]))
                return 1
            print("OK: HAP python resources match target rev=%s entries=%s" % (
                res.get("rev"), res.get("entries")))
            return 0
        res = pack(root, check_only=args.check, force=args.force)
        if not res["ok"]:
            print("FAIL: " + res["message"])
            return 1
        print("OK: " + res["message"])
        return 0
    except PackError as exc:
        print("FAIL: %s" % exc)
        return 1


if __name__ == "__main__":
    sys.exit(main())
