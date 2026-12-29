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
rpc_gate = threading.Event()
rpc_order = []


def fake_parse(url, **kw):
    seen["parse"] = (url, kw)
    gate.wait(2)
    key = "parse:demo"
    if url.endswith("/v2"):
        key = "parse:two"
    elif url.endswith("/restart"):
        key = "parse:three"
    elif url.endswith("/choice"):
        key = "parse:choice"
    elif "/seq/" in url:
        seen["seq"] = seen.get("seq", 0) + 1
        key = f"parse:seq-{seen['seq']}"
    data = {"key": key, "title": "Demo", "videos": [{"key": key}]}
    if url.endswith("/choice"):
        data["options"] = [
            {"tag": "same", "choice": "choice-video", "kind": "video"},
            {"tag": "same", "choice": "choice-audio", "kind": "audio"},
        ]
    return json.dumps(data)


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


def fake_rpc_echo(value):
    rpc_order.append(value)
    return {"value": value, "thread": threading.get_ident()}


def fake_rpc_slow(value):
    rpc_gate.wait(3)
    rpc_order.append(value)
    return {"value": value}


def fake_rpc_fail():
    raise RuntimeError("rpc boom")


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
    ab.rpc_echo = fake_rpc_echo
    ab.rpc_slow = fake_rpc_slow
    ab.rpc_fail = fake_rpc_fail
    return ab


def load_bridge():
    sys.modules["android_bridge"] = make_fake_ab()
    sys.modules["app"] = types.SimpleNamespace(branding=types.SimpleNamespace(VERSION="test"))
    spec = importlib.util.spec_from_file_location("bridge_under_test", ROOT / "python/bridge.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    # 模拟测试专用的假上游方法：仅扩展测试进程内白名单，不进入生产白名单。
    mod.BRIDGE_CALL_WHITELIST = set(mod.BRIDGE_CALL_WHITELIST) | {"history_query"}
    mod.RPC_CALL_WHITELIST = set(mod.RPC_CALL_WHITELIST) | {"rpc_echo", "rpc_slow", "rpc_fail"}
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


def wait_rpc(bridge, job_id, timeout=3.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        reply = invoke(bridge, "rpc_take", {"id": job_id})
        if reply.get("state") != "pending":
            return reply
        time.sleep(0.01)
    raise AssertionError("timeout waiting for rpc " + job_id)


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
        lim = invoke(bridge, "set_speed_limit", {"speed_limit_kb": 256})
        assert lim["ok"] is True and lim["speed_limit_kb"] == 256, lim
        assert bridge.STATE["speed_limit_kb"] == 256
        lim = invoke(bridge, "set_speed_limit", {"speed_limit_kb": -5})
        assert lim["ok"] is True and lim["speed_limit_kb"] == 0, lim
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
        # Network RPC runs in a Python worker and never blocks invoke/rpc_take.
        rpc_gate.clear()
        rpc_order.clear()
        main_thread = threading.get_ident()
        started = time.monotonic()
        slow = invoke(bridge, "rpc_submit", {"name": "rpc_slow", "args": {"value": 1}})
        elapsed = time.monotonic() - started
        assert slow["ok"] and slow["id"] and elapsed < 0.5, (slow, elapsed)
        assert invoke(bridge, "rpc_take", {"id": slow["id"]})["state"] == "pending"
        second = invoke(bridge, "rpc_submit", {"name": "rpc_echo", "args": {"value": 2}})
        assert second["ok"] and second["id"] != slow["id"]
        assert invoke(bridge, "rpc_take", {"id": second["id"]})["state"] == "pending"
        rpc_gate.set()
        r1 = wait_rpc(bridge, slow["id"])
        r2 = wait_rpc(bridge, second["id"])
        assert r1["ok"] and r1["state"] == "done" and r1["result"]["value"] == 1, r1
        assert r2["ok"] and r2["result"]["value"] == 2, r2
        assert r2["result"]["thread"] != main_thread
        assert rpc_order == [1, 2], rpc_order
        failed = invoke(bridge, "rpc_submit", {"name": "rpc_fail", "args": {}})
        rf = wait_rpc(bridge, failed["id"])
        assert rf["ok"] is False and rf["state"] == "error" and "rpc boom" in rf["error"], rf
        assert invoke(bridge, "rpc_take", {"id": "rpc-does-not-exist"})["state"] == "missing"
        assert invoke(bridge, "rpc_submit", {"name": "missing_method", "args": {}})["ok"] is False
        checks += 1
        # A reparse keeps the saved choice even when several formats share a tag.
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(pathlib.Path(tmp) / "choice"),
            "reparse_url": "https://example.test/choice", "choice": "choice-audio",
            "tag": "same", "want_subs": False, "task_id": "t-choice"
        }) == {"ok": True}
        done = wait_event(bridge, "download_done")
        assert done["task_id"] == "t-choice" and seen["download"][0] == "parse:choice", done
        assert seen["download"][1] == "choice-audio", seen["download"]
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-choice"}) == {"ok": True}
        checks += 1
        # Two parses keep both keys available for queued downloads.
        assert invoke(bridge, "parse", {"url": "https://example.test/v2"}) == {"ok": True}
        parsed = wait_event(bridge, "parsed")
        assert parsed["data"]["key"] == "parse:two" and parsed["url"] == "https://example.test/v2"
        assert invoke(bridge, "status")["keys"] == 3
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
        assert invoke(bridge, "status")["keys"] == 4
        checks += 1
        # A reparse worker pins the new key under its task id until the service unpins it.
        assert bridge.STATE["pins"].get("t-restart") == "parse:three"
        assert invoke(bridge, "pin_task_key", {"task_id": "t-restart", "key": "parse:three"}) == {"ok": True, "error": ""}
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-pause"}) == {"ok": True}
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-restart"}) == {"ok": True}
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-pause"}) == {"ok": True}
        checks += 1
        rel = invoke(bridge, "release_keys")
        assert rel["ok"] is True and rel["pinned"] == 0 and rel["released"] >= 4, rel
        assert invoke(bridge, "status")["keys"] == 0 and len(released) >= 4
        checks += 1
        # A continuous parse stream bounds unpinned keys at MAX_KEYS and never leaks.
        for i in range(70):
            assert invoke(bridge, "parse", {"url": f"https://example.test/seq/{i}"}) == {"ok": True}
            parsed = wait_event(bridge, "parsed")
            assert parsed["data"]["key"] == f"parse:seq-{i + 1}"
        st = invoke(bridge, "status")
        assert st["keys"] == bridge.MAX_KEYS and st["pinned"] == 0, st
        assert released.count("parse:seq-1") == 1 and released.count("parse:seq-7") == 0
        assert len(released) == len(set(released)), "each key released at most once"
        checks += 1
        # A pinned (queued/paused) key survives more than MAX_KEYS new parses.
        assert invoke(bridge, "pin_task_key", {"task_id": "tq", "key": "parse:seq-7"}) == {"ok": True, "error": ""}
        missing = invoke(bridge, "pin_task_key", {"task_id": "tx", "key": "parse:missing"})
        assert missing["ok"] is False, missing
        for i in range(70, 76):
            assert invoke(bridge, "parse", {"url": f"https://example.test/seq/{i}"}) == {"ok": True}
            wait_event(bridge, "parsed")
        st = invoke(bridge, "status")
        assert "parse:seq-7" in bridge.STATE["keys"] and st["pinned"] == 1, st
        assert released.count("parse:seq-7") == 0
        del_rel = invoke(bridge, "release_keys")
        assert del_rel["pinned"] == 1 and "parse:seq-7" in bridge.STATE["keys"]
        checks += 1
        # Unpinning a task makes its key evictable again; no double release.
        assert invoke(bridge, "unpin_task_key", {"task_id": "tq"}) == {"ok": True}
        after_unpin = invoke(bridge, "release_keys")
        assert after_unpin["ok"] is True and after_unpin["pinned"] == 0
        assert "parse:seq-7" in released and released.count("parse:seq-7") == 1
        assert invoke(bridge, "status")["pinned"] == 0
        checks += 1
        # Worker reparse pin survives release_keys while the owning task is active.
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(pathlib.Path(tmp) / "restart2"),
            "reparse_url": "https://example.test/restart", "want_subs": False, "task_id": "t-rep2"
        }) == {"ok": True}
        done = wait_event(bridge, "download_done")
        assert done["task_id"] == "t-rep2" and bridge.STATE["pins"].get("t-rep2") == "parse:three"
        assert invoke(bridge, "release_keys")["pinned"] == 1
        assert bridge.STATE["keys"] == ["parse:three"]
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-rep2"}) == {"ok": True}
        checks += 1
    print(f"OK: bridge contract checks passed ({checks})")


if __name__ == "__main__":
    main()
