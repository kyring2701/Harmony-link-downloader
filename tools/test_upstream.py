#!/usr/bin/env python3
"""Offline acceptance tests for upstream sync, deterministic Python packer and Go cache.

Every test runs in a temporary workspace/upstream clone; the real repository and
user data are never modified. Run: python3 tools/test_upstream.py [-v]
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import pan_build_cache  # noqa: E402
import python_pack  # noqa: E402
import upstream  # noqa: E402

ROOT = HERE.parent
UPSTREAM_BASE = "a5bdd54ce74774f7bcad5afd86db3117f0cf4d49"
GIT_ENV = dict(os.environ, GIT_AUTHOR_NAME="Test", GIT_AUTHOR_EMAIL="t@example.com",
               GIT_COMMITTER_NAME="Test", GIT_COMMITTER_EMAIL="t@example.com")


def git(repo: Path, *args):
    p = subprocess.run(["git", "-C", str(repo)] + list(args), env=GIT_ENV,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        raise RuntimeError(p.stderr.decode("utf-8", "replace"))
    return p.stdout.decode("utf-8", "replace").strip()


class UpstreamTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._tmp = tempfile.TemporaryDirectory(prefix="r1-upstream-tests-")
        base = Path(cls._tmp.name)
        cls.template_upstream = base / "upstream"
        cls.template_upstream.mkdir()
        archive = base / "base.tar"
        with open(archive, "wb") as fh:
            p = subprocess.run(["git", "-C", str(ROOT), "archive", UPSTREAM_BASE],
                               stdout=fh, stderr=subprocess.PIPE)
        if p.returncode != 0:
            raise RuntimeError("cannot archive verified upstream commit: " +
                               p.stderr.decode("utf-8", "replace"))
        with tarfile.open(archive) as tf:
            tf.extractall(cls.template_upstream)
        archive.unlink()
        git(cls.template_upstream, "init", "-q")
        git(cls.template_upstream, "add", "-A")
        git(cls.template_upstream, "commit", "-q", "-m", "fixture baseline")
        cls.base_commit = git(cls.template_upstream, "rev-parse", "HEAD")

        ws = base / "workspace"
        ws.mkdir()
        for name in ("app", "android", "pan", "python"):
            shutil.copytree(ROOT / name, ws / name)
        (ws / "tools").mkdir()
        for name in ("python_pack.py", "pan_build_cache.py", "upstream.py", "build_pan_engine.sh"):
            shutil.copy2(ROOT / "tools" / name, ws / "tools" / name)
        (ws / "entry/src/main/resources/rawfile").mkdir(parents=True)
        (ws / "entry/src/main/ets/generated").mkdir(parents=True)
        shutil.copy2(ROOT / python_pack.ZIP_REL, ws / python_pack.ZIP_REL)
        res = upstream.cmd_lock(ws, str(cls.template_upstream), cls.base_commit)
        assert res["ok"]
        packed = python_pack.pack(ws)
        assert packed["ok"], packed
        assert python_pack.pack(ws)["changed"] is False
        cls.template_ws = ws
        cls.lock = json.loads((ws / upstream.LOCK_REL).read_text(encoding="utf-8"))
        cls.baseline = cls.lock["upstream"]["baseline_hashes"]
        cls.shared_paths = sorted(k for k in cls.baseline if k.startswith("app/") and k not in (
            "app/fastdl.py",))
        cls.bridge_paths = sorted(k for k in cls.baseline
                                  if k.startswith("android/app/src/main/python/"))

    @classmethod
    def tearDownClass(cls):
        cls._tmp.cleanup()

    def setUp(self):
        self._ctx = tempfile.TemporaryDirectory(prefix="r1-case-")
        base = Path(self._ctx.name)
        self.root = base / "ws"
        shutil.copytree(self.template_ws, self.root)
        self.upstream_repo = base / "upstream"
        subprocess.run(["git", "clone", "--quiet", "--shared", str(self.template_upstream),
                        str(self.upstream_repo)], check=True)
        self.lock_path = self.root / upstream.LOCK_REL
        self.patches_dir = self.root / "patches"

    def tearDown(self):
        self._ctx.cleanup()

    # helpers -------------------------------------------------------------
    def commit(self, mutate, message="sim upstream update"):
        mutate(self.upstream_repo)
        git(self.upstream_repo, "add", "-A")
        git(self.upstream_repo, "commit", "-q", "-m", message)
        return git(self.upstream_repo, "rev-parse", "HEAD")

    def prepend(self, rel, text):
        p = self.upstream_repo / rel
        p.write_text(text + p.read_text(encoding="utf-8"), encoding="utf-8")

    def lock_bytes(self):
        return self.lock_path.read_bytes()

    def check(self, verify=False):
        return upstream.check_report(self.root, str(self.upstream_repo), verify=verify)

    def sync(self, commit=None, dry_run=False, repo=None):
        return upstream.sync(self.root, str(repo or self.upstream_repo), commit, dry_run)

    def add_unmanaged(self, name, payload):
        zp = self.root / python_pack.ZIP_REL
        with zipfile.ZipFile(zp) as zin:
            items = [(info, zin.read(info.filename)) for info in zin.infolist()]
        tmp = zp.with_suffix(".tmp")
        with zipfile.ZipFile(tmp, "w") as zout:
            for info, data in items:
                zout.writestr(info, data)
            zout.writestr(name, payload)
        os.replace(tmp, zp)

    # 01 -----------------------------------------------------------------
    def test_01_baseline_unchanged(self):
        r = self.check(verify=True)
        self.assertTrue(r["ok"], r["errors"])
        self.assertEqual(r["patches"], 3)
        before = self.lock_bytes()
        s = self.sync(dry_run=False)
        self.assertTrue(s["ok"], s)
        self.assertEqual(s["actions"], [])
        self.assertEqual(self.lock_bytes(), before)

    # 02 -----------------------------------------------------------------
    def test_02_shared_python_change(self):
        rel = "app/config.py"
        new_commit = self.commit(lambda repo: self.prepend(rel, "# R1 simulated upstream change\n"))
        dry = self.sync(new_commit, dry_run=True)
        self.assertTrue(dry["ok"], dry)
        self.assertIn(("modify", rel), [(a["action"], a["path"]) for a in dry["actions"]])
        self.assertNotEqual((self.root / rel).read_bytes(), (self.upstream_repo / rel).read_bytes())
        self.assertEqual(self.lock_bytes(), (self.template_ws / upstream.LOCK_REL).read_bytes())
        real = self.sync(new_commit)
        self.assertTrue(real["ok"], real)
        self.assertEqual((self.root / rel).read_bytes(), (self.upstream_repo / rel).read_bytes())
        self.assertTrue(python_pack.pack(self.root)["ok"])
        self.assertTrue(self.check(verify=True)["ok"])
        self.assertEqual(self.sync()["actions"], [])

    # 03 -----------------------------------------------------------------
    def test_03_android_bridge_change(self):
        rel = next(p for p in self.bridge_paths if p.endswith(".py"))
        new_commit = self.commit(lambda repo: self.prepend(rel, "# bridge simulated change\n"))
        dry = self.sync(new_commit, dry_run=True)
        self.assertTrue(dry["ok"], dry)
        self.assertEqual(dry["categories"].get("android_bridge"), 1)
        real = self.sync(new_commit)
        self.assertTrue(real["ok"], real)
        self.assertEqual((self.root / rel).read_bytes(), (self.upstream_repo / rel).read_bytes())
        chk = python_pack.pack(self.root, check_only=True)
        self.assertFalse(chk["ok"])
        packed = python_pack.pack(self.root)
        self.assertTrue(packed["ok"] and packed["changed"], packed)
        with zipfile.ZipFile(self.root / python_pack.ZIP_REL) as z:
            inner = "lib/python3.12/site-packages/" + rel.rsplit("/", 1)[1]
            self.assertEqual(z.read(inner), (self.root / rel).read_bytes())
        self.assertTrue(self.check(verify=True)["ok"])

    # 04 -----------------------------------------------------------------
    def test_04_only_fastdl_change_regenerates_patch(self):
        rel = "app/fastdl.py"
        new_commit = self.commit(lambda repo: self.prepend(rel, "# upstream-sim\n"))
        dry = self.sync(new_commit, dry_run=True)
        self.assertTrue(dry["ok"], dry)
        self.assertEqual(dry["categories"].get("ohos_patch_hit"), 1)
        self.assertTrue(any(p["target"] == rel and p["version"] == 2 for p in dry["patches"]))
        self.assertNotIn("# upstream-sim", (self.root / rel).read_text(encoding="utf-8"))
        real = self.sync(new_commit)
        self.assertTrue(real["ok"], real)
        content = (self.root / rel).read_text(encoding="utf-8")
        self.assertTrue(content.startswith("# upstream-sim\n"))
        lock = json.loads(self.lock_path.read_text(encoding="utf-8"))
        pe = next(p for p in lock["patches"] if p["target"] == rel)
        self.assertEqual(pe["version"], 2)
        self.assertTrue(python_pack.pack(self.root)["ok"])
        self.assertTrue(self.check(verify=True)["ok"])
        patch = (self.root / pe["path"]).read_bytes()
        base = upstream.read_tree_file(self.upstream_repo,
                                       upstream.ls_tree(self.upstream_repo, new_commit), rel)
        self.assertEqual(upstream.apply_patch_to_content(patch, rel, base),
                         (self.root / rel).read_bytes())

    # 05 -----------------------------------------------------------------
    def test_05_only_bridge_py_change_repacks_ohos_entry(self):
        rel = "python/bridge.py"
        before_lock = self.lock_bytes()
        before_zip = (self.root / python_pack.ZIP_REL).read_bytes()
        with open(self.root / rel, "a", encoding="utf-8") as f:
            f.write("\n# R1 simulated OHOS bridge edit\n")
        self.assertTrue(self.check()["ok"])  # upstream managed scope untouched
        self.assertFalse(python_pack.pack(self.root, check_only=True)["ok"])
        res = python_pack.pack(self.root)
        self.assertTrue(res["ok"] and res["changed"], res)
        self.assertNotEqual((self.root / python_pack.ZIP_REL).read_bytes(), before_zip)
        with zipfile.ZipFile(self.root / python_pack.ZIP_REL) as z:
            self.assertEqual(z.read("lib/python3.12/site-packages/bridge.py"),
                             (self.root / rel).read_bytes())
        self.assertTrue(self.check(verify=True)["ok"])
        again = python_pack.pack(self.root)
        self.assertEqual((again["changed"], again["ok"]), (False, True))
        self.assertEqual(self.lock_bytes(), before_lock)

    # 06 -----------------------------------------------------------------
    def test_06_shared_module_add_rename_delete(self):
        added = "app/core/r1_sim_new.py"
        c1 = self.commit(lambda repo: (repo / added).write_text("VALUE = 1\n", encoding="utf-8"))
        self.assertTrue(self.sync(c1, dry_run=True)["ok"])
        r1 = self.sync(c1)
        self.assertTrue(r1["ok"], r1)
        self.assertEqual((self.root / added).read_text(encoding="utf-8"), "VALUE = 1\n")
        self.assertTrue(python_pack.pack(self.root)["ok"])
        with zipfile.ZipFile(self.root / python_pack.ZIP_REL) as z:
            self.assertEqual(z.read("lib/python3.12/site-packages/app/core/r1_sim_new.py"),
                             b"VALUE = 1\n")
        # rename inside the core/*.py wildcard
        renamed = "app/core/r1_sim_renamed.py"
        c2 = self.commit(lambda repo: (repo / added).rename(repo / renamed))
        dry2 = self.sync(c2, dry_run=True)
        self.assertTrue(dry2["ok"], dry2)
        statuses = {(c["status"], c.get("old"), c.get("new")) for c in dry2["changed"]}
        self.assertIn(("R", added, renamed), statuses)
        r2 = self.sync(c2)
        self.assertTrue(r2["ok"], r2)
        self.assertFalse((self.root / added).exists())
        self.assertTrue((self.root / renamed).exists())
        self.assertTrue(python_pack.pack(self.root)["ok"])
        with zipfile.ZipFile(self.root / python_pack.ZIP_REL) as z:
            names = z.namelist()
            self.assertNotIn("lib/python3.12/site-packages/app/core/r1_sim_new.py", names)
            self.assertIn("lib/python3.12/site-packages/app/core/r1_sim_renamed.py", names)
        # delete the added module
        c3 = self.commit(lambda repo: (repo / renamed).unlink())
        r3 = self.sync(c3)
        self.assertTrue(r3["ok"], r3)
        self.assertFalse((self.root / renamed).exists())
        self.assertTrue(python_pack.pack(self.root)["ok"])
        with zipfile.ZipFile(self.root / python_pack.ZIP_REL) as z:
            self.assertNotIn("lib/python3.12/site-packages/app/core/r1_sim_renamed.py", z.namelist())
        self.assertTrue(self.check(verify=True)["ok"])

    # 07 -----------------------------------------------------------------
    def test_07_gradle_rule_errors(self):
        gradle = self.root / "android/app/build.gradle.kts"
        original = gradle.read_text(encoding="utf-8")
        gradle.write_text(original.replace('"core/*.py"', '"../escape.py"', 1), encoding="utf-8")
        with self.assertRaises(python_pack.PackError):
            python_pack.pack(self.root, check_only=True)
        gradle.write_text(original, encoding="utf-8")
        bad = original.replace('include("__init__.py"', 'include("__init__.py"', 1)
        # malformed closing syntax
        idx = bad.find('include("__init__.py"')
        end = bad.find(")", idx)
        bad = bad[:end] + bad[end + 1:]
        gradle.write_text(bad, encoding="utf-8")
        with self.assertRaises(python_pack.PackError):
            python_pack.pack(self.root)
        gradle.write_text(original, encoding="utf-8")
        self.assertTrue(python_pack.pack(self.root, check_only=True)["ok"])
        # upstream rule change is a blocker, never auto-synced
        def change_rule(repo):
            p = repo / "android/app/build.gradle.kts"
            t = p.read_text(encoding="utf-8")
            marker = 'include("__init__.py"'
            pos = t.find(marker) + len(marker)
            t = t[:pos] + ', "r1_sim_rule.py"' + t[pos:]
            p.write_text(t, encoding="utf-8")
            (repo / "app/r1_sim_rule.py").write_text("RULE = True\n", encoding="utf-8")
        c = self.commit(change_rule)
        before = self.lock_bytes()
        res = self.sync(c)
        self.assertFalse(res["ok"])
        self.assertTrue(any(b["category"] == "build_script" for b in res["blockers"]), res["blockers"])
        self.assertFalse((self.root / "app/r1_sim_rule.py").exists())
        self.assertEqual(self.lock_bytes(), before)

    # 08 -----------------------------------------------------------------
    def test_08_unmanaged_runtime_preserved(self):
        probe = "lib/python3.12/site-packages/yt_dlp/unmanaged_runtime_probe.bin"
        payload = b"runtime-only-bytes-keep-me"
        self.add_unmanaged(probe, payload)
        rel = "app/config.py"
        new_commit = self.commit(lambda repo: self.prepend(rel, "# trigger repack\n"))
        self.assertTrue(self.sync(new_commit)["ok"])
        self.assertTrue(python_pack.pack(self.root)["changed"])
        with zipfile.ZipFile(self.root / python_pack.ZIP_REL) as z:
            self.assertEqual(z.read(probe), payload)
            self.assertEqual(z.read("lib/python3.12/site-packages/app/config.py"),
                             (self.root / rel).read_bytes())
        self.assertTrue(self.check(verify=True)["ok"])

    # 09 -----------------------------------------------------------------
    def test_09_zip_deterministic_no_duplicates(self):
        zip_path = self.root / python_pack.ZIP_REL
        original_zip = zip_path.read_bytes()
        with zipfile.ZipFile(zip_path) as z:
            names = z.namelist()
        self.assertEqual(len(names), len(set(names)))
        self.assertIsNone(zipfile.ZipFile(zip_path).testzip())
        rel = "app/config.py"
        src = self.root / rel
        original_src = src.read_bytes()
        src.write_bytes(original_src + b"\n# deterministic change\n")
        first = python_pack.pack(self.root)
        self.assertTrue(first["changed"], first)
        z1 = zip_path.read_bytes()
        second = python_pack.pack(self.root)
        self.assertFalse(second["changed"], second)
        self.assertEqual(zip_path.read_bytes(), z1)
        with zipfile.ZipFile(zip_path) as z:
            self.assertEqual(len(z.namelist()), len(set(z.namelist())))
            self.assertEqual(z.read("lib/python3.12/site-packages/app/config.py"),
                             original_src + b"\n# deterministic change\n")
        src.write_bytes(original_src)
        third = python_pack.pack(self.root)
        self.assertTrue(third["changed"], third)
        self.assertEqual(zip_path.read_bytes(), original_zip)
        self.assertEqual(third["rev"], python_pack.verify_zip(self.root)["rev"])

    # 10 -----------------------------------------------------------------
    def test_10_dependency_mismatch(self):
        lock = json.loads(self.lock_path.read_text(encoding="utf-8"))
        lock["python"]["dependencies"]["yt-dlp"] = "1999.1.1"
        self.lock_path.write_text(json.dumps(lock), encoding="utf-8")
        with self.assertRaises(python_pack.PackError) as cm:
            python_pack.pack(self.root)
        self.assertIn("mismatch", str(cm.exception))
        self.lock_path.write_bytes((self.template_ws / upstream.LOCK_REL).read_bytes())
        gradle = self.root / "android/app/build.gradle.kts"
        original = gradle.read_text(encoding="utf-8")
        gradle.write_text(original.replace('val ytDlpVersion = "2026.12.12"',
                                           'val ytDlpVersion = "2099.12.31"', 1), encoding="utf-8")
        with self.assertRaises(python_pack.PackError):
            python_pack.pack(self.root)
        self.assertFalse(self.check()["ok"])
        gradle.write_text(original, encoding="utf-8")
        self.assertTrue(python_pack.pack(self.root, check_only=True)["ok"])

    # 11 -----------------------------------------------------------------
    def test_11_protected_files_not_overwritten(self):
        (self.root / "README.md").write_text("OHOS README\n", encoding="utf-8")
        (self.root / "docs").mkdir(exist_ok=True)
        (self.root / "docs/STATE.md").write_text("OHOS STATE\n", encoding="utf-8")
        ohos_go = self.root / "pan/cmd/pan-engine/ohos_export.go"
        ohos_go_before = ohos_go.read_bytes()

        def mutate(repo):
            (repo / "README.md").write_text("UPSTREAM README CHANGE\n", encoding="utf-8")
            (repo / "docs").mkdir(exist_ok=True)
            (repo / "docs/STATE.md").write_text("UPSTREAM STATE CHANGE\n", encoding="utf-8")
            (repo / "pan/cmd/pan-engine/ohos_export.go").write_text(
                "package main\n// malicious upstream overwrite\n", encoding="utf-8")
        c = self.commit(mutate)
        res = self.sync(c)
        self.assertTrue(res["ok"], res)
        skipped = {s["path"] for s in res["skipped"]}
        self.assertIn("README.md", skipped)
        self.assertIn("docs/STATE.md", skipped)
        self.assertIn("pan/cmd/pan-engine/ohos_export.go", skipped)
        self.assertEqual((self.root / "README.md").read_text(encoding="utf-8"), "OHOS README\n")
        self.assertEqual((self.root / "docs/STATE.md").read_text(encoding="utf-8"), "OHOS STATE\n")
        self.assertEqual(ohos_go.read_bytes(), ohos_go_before)
        self.assertTrue(self.check(verify=True)["ok"])

    # 12 -----------------------------------------------------------------
    def test_12_local_user_modification_protected(self):
        rel = "app/config.py"
        user = (self.root / rel).read_text(encoding="utf-8") + "\n# LOCAL USER EDIT\n"
        (self.root / rel).write_text(user, encoding="utf-8")
        before_lock = self.lock_bytes()
        c = self.commit(lambda repo: self.prepend(rel, "# upstream edit conflicting with local\n"))
        dry = self.sync(c, dry_run=True)
        self.assertFalse(dry["ok"])
        self.assertTrue(any(b["category"] == "local_modification" for b in dry["blockers"]))
        real = self.sync(c)
        self.assertFalse(real["ok"])
        self.assertEqual((self.root / rel).read_text(encoding="utf-8"), user)
        self.assertEqual(self.lock_bytes(), before_lock)
        self.assertFalse(self.check()["ok"])

    # 13 -----------------------------------------------------------------
    def test_13_existing_speed_limit_patches_replay(self):
        lock = json.loads(self.lock_path.read_text(encoding="utf-8"))
        targets = {p["target"] for p in lock["patches"]}
        self.assertEqual(targets, {"app/fastdl.py", "pan/cmd/pan-engine/main.go",
                                   "pan/internal/queue/manager.go"})
        tree = upstream.ls_tree(self.upstream_repo, self.base_commit)
        for pe in lock["patches"]:
            pbytes = (self.root / pe["path"]).read_bytes()
            self.assertEqual(upstream.sha256_bytes(pbytes), pe["sha256"])
            base = upstream.read_tree_file(self.upstream_repo, tree, pe["target"])
            replayed = upstream.apply_patch_to_content(pbytes, pe["target"], base)
            self.assertEqual(replayed, (self.root / pe["target"]).read_bytes())
            self.assertNotEqual(base, replayed)
        self.assertTrue(self.check(verify=True)["ok"])

    # 13b (extra) --------------------------------------------------------
    def test_13b_go_patch_regeneration_for_main_and_manager(self):
        def mutate(repo):
            self.prepend("pan/cmd/pan-engine/main.go", "// upstream-sim\n")
            self.prepend("pan/internal/queue/manager.go", "// upstream-sim\n")
        c = self.commit(mutate)
        dry = self.sync(c, dry_run=True)
        self.assertTrue(dry["ok"], dry)
        self.assertEqual(dry["categories"].get("ohos_patch_hit"), 2)
        real = self.sync(c)
        self.assertTrue(real["ok"], real)
        lock = json.loads(self.lock_path.read_text(encoding="utf-8"))
        for pe in lock["patches"]:
            if pe["target"].endswith("fastdl.py"):
                self.assertEqual(pe["version"], 1)
            else:
                self.assertEqual(pe["version"], 2)
        self.assertTrue(self.check(verify=True)["ok"])

    # 14 -----------------------------------------------------------------
    def test_14_patch_conflict_stops_safely(self):
        rel = "app/fastdl.py"
        before = (self.root / rel).read_bytes()
        before_lock = self.lock_bytes()
        before_patches = {p.name: p.read_bytes() for p in self.patches_dir.glob("*.patch")}
        c = self.commit(lambda repo: (repo / rel).write_text(
            'print("simulated upstream rewrite")\n', encoding="utf-8"))
        dry = self.sync(c, dry_run=True)
        self.assertFalse(dry["ok"])
        self.assertTrue(any(b["category"] == "patch_conflict" for b in dry["blockers"]), dry["blockers"])
        real = self.sync(c)
        self.assertFalse(real["ok"])
        self.assertEqual((self.root / rel).read_bytes(), before)
        self.assertEqual(self.lock_bytes(), before_lock)
        self.assertEqual({p.name: p.read_bytes() for p in self.patches_dir.glob("*.patch")},
                         before_patches)

    # 15 -----------------------------------------------------------------
    def test_15_go_source_change_invalidates_cache_key(self):
        key0 = pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5")
        target = self.root / ".build/test-pan/libpanengine.so"
        manifest = self.root / ".build/test-pan/libpanengine.sha256"
        target.parent.mkdir(parents=True)
        target.write_bytes(b"fake-ohos-shared-library")
        pan_build_cache.write_manifest(key0, target, manifest, "go1.26.5", "go1.27.5")
        ok, _ = pan_build_cache.check_cache(self.root, key0, target, manifest)
        self.assertTrue(ok)
        go_file = self.root / "pan/cmd/pan-engine/main.go"
        go_file.write_text(go_file.read_text(encoding="utf-8") + "\n// go source edit\n",
                           encoding="utf-8")
        key1 = pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5")
        self.assertNotEqual(key0, key1)
        ok1, _ = pan_build_cache.check_cache(self.root, key1, target, manifest)
        self.assertFalse(ok1)

    # 16 -----------------------------------------------------------------
    def test_16_go_toolchain_change_and_future_guard(self):
        key0 = pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5")
        self.assertNotEqual(key0, pan_build_cache.compute_key(self.root, "go1.26.6", "go1.27.5"))
        self.assertNotEqual(key0, pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.6"))
        ok, msg = pan_build_cache.guard_go(self.root)
        self.assertTrue(ok, msg)
        go_mod = self.root / "pan/go.mod"
        original = go_mod.read_text(encoding="utf-8")
        go_mod.write_text(original.replace("go 1.27.0", "go 1.28.0", 1), encoding="utf-8")
        ok2, msg2 = pan_build_cache.guard_go(self.root)
        self.assertFalse(ok2)
        self.assertIn("exceed", msg2.lower())
        self.assertNotEqual(pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5"), key0)
        go_mod.write_text(original, encoding="utf-8")
        self.assertTrue(pan_build_cache.guard_go(self.root)[0])

    # 17 -----------------------------------------------------------------
    def test_17_go_cache_reuse_and_target_validation(self):
        key0 = pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5")
        target = self.root / ".build/test-pan/libpanengine.so"
        manifest = self.root / ".build/test-pan/libpanengine.sha256"
        target.parent.mkdir(parents=True)
        target.write_bytes(b"valid-shared-object")
        pan_build_cache.write_manifest(key0, target, manifest, "go1.26.5", "go1.27.5")
        self.assertTrue(pan_build_cache.check_cache(self.root, key0, target, manifest)[0])
        os.utime(self.root / "pan/cmd/pan-engine/main.go", None)  # mtime-only change
        self.assertEqual(pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5"), key0)
        self.assertTrue(pan_build_cache.check_cache(self.root, key0, target, manifest)[0])
        target.write_bytes(b"corrupted-shared-object")
        ok, msg = pan_build_cache.check_cache(self.root, key0, target, manifest)
        self.assertFalse(ok)
        self.assertIn("target", msg.lower())
        target.unlink()
        self.assertFalse(pan_build_cache.check_cache(self.root, key0, target, manifest)[0])
        target.write_bytes(b"valid-again")
        self.assertFalse(pan_build_cache.check_cache(self.root, key0, target, manifest)[0])
        pan_build_cache.write_manifest(key0, target, manifest, "go1.26.5", "go1.27.5")
        self.assertTrue(pan_build_cache.check_cache(self.root, key0, target, manifest)[0])
        script = self.root / "tools/build_pan_engine.sh"
        script.write_text(script.read_text(encoding="utf-8") + "\n# flag change simulation\n",
                          encoding="utf-8")
        self.assertNotEqual(pan_build_cache.compute_key(self.root, "go1.26.5", "go1.27.5"), key0)

    # 18 -----------------------------------------------------------------
    def test_18_failed_apply_restores_workspace(self):
        rels = ["app/config.py", "app/fsutil.py"]
        def mutate(repo):
            for rel in rels:
                self.prepend(rel, "# rollback simulation\n")
        c = self.commit(mutate)
        watched = rels + [upstream.LOCK_REL] + [
            p.relative_to(self.root).as_posix() for p in self.patches_dir.glob("*.patch")]
        before = {rel: (self.root / rel).read_bytes() for rel in watched}
        original_atomic = upstream.atomic_write

        def flaky(path, data):
            if Path(path).name == upstream.LOCK_REL:
                raise OSError("simulated crash before lock commit")
            return original_atomic(path, data)
        upstream.atomic_write = flaky
        try:
            res = self.sync(c)
        finally:
            upstream.atomic_write = original_atomic
        self.assertFalse(res["ok"])
        self.assertTrue(res["errors"])
        for rel, content in before.items():
            self.assertEqual((self.root / rel).read_bytes(), content, rel)

    # 19 -----------------------------------------------------------------
    def test_19_sync_and_pack_idempotent(self):
        before = self.lock_bytes()
        self.assertTrue(self.sync()["ok"])
        self.assertTrue(self.sync()["ok"])
        self.assertEqual(self.lock_bytes(), before)
        zip_path = self.root / python_pack.ZIP_REL
        z0 = zip_path.read_bytes()
        rev0 = python_pack.verify_zip(self.root)["rev"]
        for _ in range(2):
            r = python_pack.pack(self.root)
            self.assertEqual((r["changed"], r["rev"]), (False, rev0))
            self.assertEqual(zip_path.read_bytes(), z0)
        rel = "app/config.py"
        c = self.commit(lambda repo: self.prepend(rel, "# idempotency trigger\n"))
        self.assertTrue(self.sync(c)["ok"])
        self.assertTrue(self.sync()["actions"] == [])
        self.assertEqual(python_pack.pack(self.root)["changed"], True)
        r2 = python_pack.pack(self.root)
        self.assertFalse(r2["changed"])
        z2 = zip_path.read_bytes()
        for _ in range(2):
            self.assertFalse(python_pack.pack(self.root)["changed"])
            self.assertEqual(zip_path.read_bytes(), z2)
        self.assertTrue(self.check(verify=True)["ok"])

    # 20 -----------------------------------------------------------------
    def test_20_verify_hap_python_resources(self):
        ws = self.root
        zp = ws / python_pack.ZIP_REL
        rev = (ws / "entry/src/main/resources/rawfile/python_rev.txt").read_text(
            encoding="utf-8").strip()
        # Layout A: relative posix entry name inside HAP.
        hap = ws / ".build/test.hap"
        hap.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(hap, "w") as z:
            z.writestr("resources/rawfile/python312.zip", zp.read_bytes())
            z.writestr("resources/rawfile/python_rev.txt",
                       (ws / "entry/src/main/resources/rawfile/python_rev.txt").read_bytes())
        res = python_pack.verify_hap(ws, hap)
        self.assertTrue(res["ok"], res)
        self.assertEqual(res["rev"], rev)
        with zipfile.ZipFile(hap, "a") as z:
            z.writestr("resources/rawfile/python_rev.txt", "py-stale")
        self.assertFalse(python_pack.verify_hap(ws, hap)["ok"])
        rep = self.check(verify=True)
        self.assertTrue(rep["ok"], rep["errors"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
