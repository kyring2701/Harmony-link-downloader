#!/usr/bin/env python3
"""Offline contract test for python/bridge.py with a fake upstream bridge.

Exercises the JSON protocol used by liblinkdown.so without needing the
embedded CPython runtime, network, or an emulator.
"""
import importlib.util
import json
import pathlib
import sys
import tempfile
import threading
import time
import types

ROOT = pathlib.Path(__file__).resolve().parent.parent
gate = threading.Event()
seen = {}
pending = []
released = []


def fake_parse(url, **kw):
    seen["parse"] = (url, kw)
    gate.wait(2)
    key = "parse:demo"
    if url.endswith("/v2"):
        key = "parse:two"
    elif url.endswith("/restart"):
        key = "parse:three"
    return json.dumps({"key": key, "title": "Demo", "videos": [{"key": key}]})


class Callback:
    def is_cancelled(self):
        return False

    def on_progress(self, done, total, speed, stage):
        seen["progress"] = (done, total)


def fake_download(key, index, out_dir, cb, want_subs, pick):
    seen["download"] = (key, index, want_subs, pick)
    cb.on_progress(5, 10, 1, "demo")
    if seen.get("cancel_on_progress"):
        seen["waiting"].set()
        seen["gate"].wait(2)
        if cb.is_cancelled():
            seen["cancelled"] = True
            return json.dumps({"error": "已取消", "cancelled": True})
        return json.dumps({"error": "未被取消"})
    seen["cancelled"] = cb.is_cancelled()
    return json.dumps({"title": "Demo", "files": ["/tmp/demo.mp4"]})


def make_fake_ab():
    ab = types.ModuleType("android_bridge")
    ab.parse = fake_parse
    ab.download = fake_download
    ab.release_result = lambda key: released.append(key)
    ab.init = lambda files, cache: None
    ab.set_media_caps = lambda caps: None
    ab.set_connections = lambda n: None
    ab.set_codec_pref = lambda v: None
    ab.set_show_hdr = lambda v: None
    ab.history_query = lambda **kw: "[]"
    return ab


def load_bridge():
    sys.modules["android_bridge"] = make_fake_ab()
    sys.modules["app"] = types.SimpleNamespace(branding=types.SimpleNamespace(VERSION="test"))
    spec = importlib.util.spec_from_file_location("bridge_under_test", ROOT / "python/bridge.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def invoke(bridge, method, payload=None):
    raw = "" if payload is None else json.dumps(payload)
    return json.loads(bridge.invoke(method, raw))


def wait_event(bridge, name, timeout=3.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        for i, ev in enumerate(pending):
            if ev["event"] == name:
                return pending.pop(i)
        reply = invoke(bridge, "poll")
        assert reply["ok"]
        pending.extend(reply["events"])
        time.sleep(0.02)
    raise AssertionError("timeout waiting for " + name)


def main():
    bridge = load_bridge()
    checks = 0
    with tempfile.TemporaryDirectory() as tmp:
        files = pathlib.Path(tmp) / "files"
        reply = invoke(bridge, "init", {
            "files_dir": str(files), "cache_dir": str(files / "cache"),
            "connections": 4, "codec_pref": "compat", "show_hdr": True,
        })
        assert reply == {"ok": True}, reply
        checks += 1
        assert invoke(bridge, "parse", {"url": "https://example.test/v"}) == {"ok": True}
        busy = invoke(bridge, "parse", {"url": "https://example.test/v2"})
        assert busy["ok"] is False and "已有任务" in busy["error"], busy
        checks += 1
        gate.set()
        parsed = wait_event(bridge, "parsed")
        assert parsed["data"]["key"] == "parse:demo"
        assert seen["parse"][0] == "https://example.test/v"
        checks += 1
        time.sleep(0.05)
        assert invoke(bridge, "download", {"key": "parse:demo", "index": 0, "want_subs": False}) == {"ok": True}
        done = wait_event(bridge, "download_done")
        assert done["data"]["files"] == ["/tmp/demo.mp4"]
        assert pathlib.Path(done["data"]["task_dir"]).is_dir()
        assert seen["download"] == ("parse:demo", 0, False, "")
        progress = wait_event(bridge, "progress")
        assert progress["done"] == 5 and progress["total"] == 10
        checks += 1
        assert invoke(bridge, "cancel") == {"ok": True}
        checks += 1
        bad = invoke(bridge, "download", {"key": "not-a-key"})
        assert bad["ok"] is False
        checks += 1
        assert invoke(bridge, "nope")["ok"] is False
        checks += 1
        result = invoke(bridge, "call", {"name": "history_query", "args": {}})
        assert result == {"ok": True, "result": "[]"}
        checks += 1
        assert invoke(bridge, "call", {"name": "missing_method", "args": {}})["ok"] is False
        checks += 1
        # Two parses keep both keys available for queued downloads.
        assert invoke(bridge, "parse", {"url": "https://example.test/v2"}) == {"ok": True}
        parsed = wait_event(bridge, "parsed")
        assert parsed["data"]["key"] == "parse:two" and parsed["url"] == "https://example.test/v2"
        assert invoke(bridge, "status")["keys"] == 2
        checks += 1
        # Pause keeps the task id and emits a dedicated paused event.
        seen["waiting"] = threading.Event()
        seen["gate"] = threading.Event()
        seen["cancel_on_progress"] = True
        assert invoke(bridge, "download", {
            "key": "parse:two", "index": 0, "out_dir": str(pathlib.Path(tmp) / "pause"),
            "want_subs": False, "task_id": "t-pause"
        }) == {"ok": True}
        assert seen["waiting"].wait(2)
        assert invoke(bridge, "cancel", {"mode": "pause"}) == {"ok": True}
        seen["gate"].set()
        paused = wait_event(bridge, "paused")
        assert paused["task_id"] == "t-pause" and paused["data"]["cancelled"] is True
        checks += 1
        # Restart/retry path reparses the source URL before downloading again.
        seen["cancel_on_progress"] = False
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(pathlib.Path(tmp) / "restart"),
            "reparse_url": "https://example.test/restart", "want_subs": True, "task_id": "t-restart"
        }) == {"ok": True}
        done = wait_event(bridge, "download_done")
        assert done["task_id"] == "t-restart" and seen["download"][0] == "parse:three"
        assert invoke(bridge, "status")["keys"] == 3
        checks += 1
        assert invoke(bridge, "release_keys") == {"ok": True}
        assert invoke(bridge, "status")["keys"] == 0 and len(released) >= 3
        checks += 1
    print(f"OK: bridge contract checks passed ({checks})")


if __name__ == "__main__":
    main()
