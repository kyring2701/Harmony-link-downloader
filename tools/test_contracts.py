#!/usr/bin/env python3
"""真实上游源码离线契约测试：AST 校验 Python 签名、Go 命令注册/协议字段；
不导入/执行任何上游业务代码，不访问网络。"""
from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import host_compat  # noqa: E402


class ContractTest(unittest.TestCase):
    def test_python_real_sources_contract(self):
        res = host_compat.scan_python_contract(REPO)
        self.assertTrue(res["ok"], res["errors"])
        for name in ("init", "parse", "download", "retain_result", "release_result",
                     "set_connections", "set_codec_pref", "set_media_caps",
                     "collection_more", "collection_entries", "qr_start", "qr_poll",
                     "bili_status", "bili_logout", "DownloadManager._build_opts",
                     "DownloadManager._extract_audio", "_phone_options", "fastdl.set_rate_limit"):
            self.assertIn(name, res["resolved"], name)
        self.assertIn("_codec_pref", res["resolved"])
        self.assertIn("_show_hdr", res["resolved"])
        self.assertTrue(res["resolved"]["fastdl.set_rate_limit"]["signature"].startswith("(bytes_per_sec"))
        self.assertTrue(res["resolved"]["DownloadManager._extract_audio"]["signature"].startswith("(self, task, source"))

    def _python_copy(self):
        tmp = Path(tempfile.mkdtemp(prefix="contract-py-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        shutil.copytree(REPO / "android/app/src/main/python", tmp / "android/app/src/main/python")
        shutil.copytree(REPO / "app", tmp / "app")
        return tmp

    def test_python_signature_change_and_missing_method_detected(self):
        tmp = self._python_copy()
        ab = tmp / "android/app/src/main/python/android_bridge.py"
        src = ab.read_text(encoding="utf-8")
        self.assertIn("def set_connections(", src)
        ab.write_text(src.replace("def set_connections(", "def set_connections(extra_arg, ", 1), encoding="utf-8")
        res = host_compat.scan_python_contract(tmp)
        self.assertFalse(res["ok"])
        self.assertTrue(any("set_connections" in e and "signature changed" in e for e in res["errors"]), res["errors"])

        tmp2 = self._python_copy()
        ab2 = tmp2 / "android/app/src/main/python/android_bridge.py"
        src2 = ab2.read_text(encoding="utf-8")
        self.assertIn("collection_more = _part_parse.collection_more", src2)
        ab2.write_text(src2.replace("collection_more = _part_parse.collection_more",
                                    "collection_more = None  # renamed", 1), encoding="utf-8")
        res2 = host_compat.scan_python_contract(tmp2)
        self.assertFalse(res2["ok"])
        self.assertTrue(any("collection_more" in e and "missing" in e for e in res2["errors"]), res2["errors"])

    def test_python_shared_module_missing_dependency(self):
        tmp = self._python_copy()
        mgr = tmp / "app/core/manager.py"
        src = mgr.read_text(encoding="utf-8")
        self.assertIn("def _extract_audio(", src)
        mgr.write_text(src.replace("def _extract_audio(", "def _extract_audio_new(", 1), encoding="utf-8")
        res = host_compat.scan_python_contract(tmp)
        self.assertFalse(res["ok"])
        self.assertTrue(any("_extract_audio" in e for e in res["errors"]), res["errors"])

    def test_contract_scan_is_static_ast_only(self):
        source = (REPO / "tools/host_compat.py").read_text(encoding="utf-8")
        self.assertNotIn("import_module(", source)
        self.assertNotIn("exec(", source)
        self.assertNotIn("subprocess", source)
        res = host_compat.scan_python_contract(REPO)
        for info in res["resolved"].values():
            self.assertIn("source", info)

    def test_go_real_sources_and_protocol_contract(self):
        res = host_compat.scan_go_contract(REPO)
        self.assertTrue(res["ok"], res["errors"])
        self.assertEqual(res["version"], "1.1.0")
        self.assertGreaterEqual(len(res["methods"]), 50)
        self.assertIn("ping", res["methods"])
        self.assertIn("listDir", res["methods"])
        self.assertIn("setSpeedBudget", res["methods"])
        self.assertIn("setSpeedBudget", res["extension_methods"])
        self.assertNotIn("setSpeedBudget", res["protocol_methods"])
        self.assertIn("speedBudgetKB", res["param_fields"])
        # 上游 protocol.json 不被扩展污染
        proto = json.loads((REPO / "pan/protocol.json").read_text(encoding="utf-8"))
        names = [m["request"]["method"] for m in proto["methods"]]
        self.assertNotIn("setSpeedBudget", names)

    def _go_copy(self):
        tmp = Path(tempfile.mkdtemp(prefix="contract-go-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        (tmp / "pan/cmd/pan-engine").mkdir(parents=True)
        shutil.copy2(REPO / "pan/cmd/pan-engine/main.go", tmp / "pan/cmd/pan-engine/main.go")
        shutil.copy2(REPO / "pan/protocol.json", tmp / "pan/protocol.json")
        return tmp

    def test_go_missing_required_field_and_unknown_protocol_method_detected(self):
        tmp = self._go_copy()
        main_p = tmp / "pan/cmd/pan-engine/main.go"
        src = main_p.read_text(encoding="utf-8")
        self.assertIn('json:"speedBudgetKB"', src)
        main_p.write_text(src.replace('json:"speedBudgetKB"', 'json:"speedBudgetKBRemoved"', 1), encoding="utf-8")
        res = host_compat.scan_go_contract(tmp)
        self.assertFalse(res["ok"])
        self.assertTrue(any("setSpeedBudget" in e and "speedBudgetKB" in e for e in res["errors"]), res["errors"])

        tmp2 = self._go_copy()
        proto_p = tmp2 / "pan/protocol.json"
        proto = json.loads(proto_p.read_text(encoding="utf-8"))
        proto["methods"].append({"request": {"id": 999, "method": "futureNoSuchMethod", "params": {}},
                                 "reply": {"id": 999, "result": None}})
        proto_p.write_text(json.dumps(proto, ensure_ascii=False), encoding="utf-8")
        res2 = host_compat.scan_go_contract(tmp2)
        self.assertFalse(res2["ok"])
        self.assertTrue(any("futureNoSuchMethod" in e and "missing in engine" in e for e in res2["errors"]), res2["errors"])

    def test_go_unknown_field_tolerant_and_extension_degrade(self):
        go = host_compat.scan_go_contract(REPO)
        fields = go["param_fields"]
        ok = host_compat.go_validate_request(go["methods"], fields, "ping", {"unknownOptional": 1})
        self.assertTrue(ok["ok"])
        self.assertEqual(ok["ignoredOptional"], ["unknownOptional"])
        missing = host_compat.go_validate_request(go["methods"], fields, "setSpeedBudget", {})
        self.assertFalse(missing["ok"])
        self.assertEqual(missing["code"], "invalid_params")
        bad_type = host_compat.go_validate_request(go["methods"], fields, "setSpeedBudget", {"speedBudgetKB": "fast"})
        self.assertFalse(bad_type["ok"])
        self.assertEqual(bad_type["code"], "invalid_params")
        # 旧引擎（无扩展命令）：缺少 setSpeedBudget 时保守不支持，不崩溃
        old_methods = [m for m in go["methods"] if m != "setSpeedBudget"]
        old = host_compat.go_validate_request(old_methods, fields, "setSpeedBudget", {"speedBudgetKB": 10})
        self.assertFalse(old["ok"])
        self.assertEqual(old["code"], "unsupported_method")
        self.assertFalse(host_compat.go_command_supported(old_methods, "setSpeedBudget"))
        self.assertTrue(host_compat.go_command_supported(old_methods, "ping"))

    def test_provider_policy_and_settings_manifest(self):
        providers = host_compat.provider_manifest(REPO)
        allowed = [p["id"] for p in providers if p["allowed"] and not p["deferred"]]
        self.assertIn("baidu", allowed)
        self.assertIn("quark", allowed)
        for pid in ("telegram", "uc", "xunlei"):
            self.assertNotIn(pid, allowed)
            self.assertFalse(host_compat.provider_allowed(providers, pid))
        self.assertFalse(host_compat.provider_allowed(providers, "unknown-new-provider"))
        settings = {s["id"]: s for s in host_compat.settings_manifest()}
        self.assertEqual(settings["connections"]["type"], "number")
        self.assertTrue(host_compat.setting_accepts(settings["connections"], 8))
        self.assertFalse(host_compat.setting_accepts(settings["connections"], 7))
        self.assertFalse(host_compat.setting_accepts(settings["connections"], "8"))
        self.assertTrue(host_compat.setting_accepts(settings["showHdr"], False))
        self.assertFalse(host_compat.setting_accepts(settings["showHdr"], "false"))
        self.assertTrue(host_compat.setting_accepts(settings["codecPref"], "compat"))
        self.assertFalse(host_compat.setting_accepts(settings["codecPref"], "unknown"))
        self.assertTrue(host_compat.setting_accepts(settings["saveDir"], "x"))
        self.assertFalse(host_compat.setting_accepts(settings["saveDir"], 1))


if __name__ == "__main__":
    unittest.main(verbosity=2)
