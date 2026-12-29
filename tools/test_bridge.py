#!/usr/bin/env python3
"""Offline contract test for python/bridge.py with a fake upstream bridge.

Exercises the JSON protocol used by liblinkdown.so without needing the
embedded CPython runtime, network, or an emulator.
"""
import importlib.util
import json
import os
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
    elif url.endswith("/restart"):
        data["video_key"] = "vk-restart"
        data["options"] = [{"tag": "restart-tag", "choice": "restart-choice"}]
    elif url.endswith("/multi"):
        data = {"videos": [
            {"key": "parse:wrong", "video_key": "vk-other", "title": "Other", "platform": "Test",
             "uploader": "u", "duration": 30,
             "options": [{"tag": "hd", "choice": "c-other"}]},
            {"key": "parse:target", "video_key": "vk-target", "title": "Target", "platform": "Test",
             "uploader": "u", "duration": 60,
             "options": [{"tag": "same", "choice": "c-low"}, {"tag": "same", "choice": "c-high"}]},
        ]}
    elif url.endswith("/gone"):
        data = {"videos": [
            {"key": "parse:wrong", "video_key": "vk-other", "title": "Other",
             "options": [{"tag": "hd", "choice": "c-other"}]},
        ]}
    elif url.endswith("/reorder"):
        data = {"key": "parse:reorder", "video_key": "vk-target", "title": "Target",
                "options": [
                    {"tag": "hd", "choice": "c-high"},
                    {"tag": "sd", "choice": "c-low"},
                ]}
    elif url.endswith("/changed"):
        data = {"key": "parse:changed", "video_key": "vk-target", "title": "Target",
                "options": [
                    {"tag": "hd", "choice": "c-high-new"},
                    {"tag": "sd", "choice": "c-low"},
                ]}
    elif url.endswith("/tagonly"):
        data = {"key": "parse:tag", "video_key": "vk-target", "title": "Target",
                "options": [
                    {"tag": "same", "choice": "c-video"},
                    {"tag": "same", "choice": "c-audio"},
                ]}
    elif url.endswith("/legacy"):
        data = {"key": "parse:legacy", "video_key": "vk-legacy", "title": "Legacy",
                "options": [{"tag": "only", "choice": "legacy-choice", "kind": "video"}]}
    return json.dumps(data)


class Callback:
    def is_cancelled(self):
        return False

    def on_progress(self, done, total, speed, stage):
        seen["progress"] = (done, total)


def fake_download(key, index, out_dir, cb, want_subs, pick):
    seen["download"] = (key, index, want_subs, pick)
    seen.setdefault("downloads", []).append((key, index))
    first_done = seen.get("dl_first_done", 5)
    if first_done is not None:
        cb.on_progress(first_done, 10, 1, "demo")
    if seen.get("cancel_on_progress"):
        seen["waiting"].set()
        seen["gate"].wait(2)
        if cb.is_cancelled():
            seen["cancelled"] = True
            return json.dumps({"error": "已取消", "cancelled": True})
        return json.dumps({"error": "未被取消"})
    seen["cancelled"] = cb.is_cancelled()
    if seen.get("dl_cancelled"):
        return json.dumps({"error": "已取消", "cancelled": True})
    files = []
    for name in seen.get("dl_return_existing", []):
        files.append(os.path.join(out_dir, name))
    for name, size in seen.get("dl_create", []):
        os.makedirs(out_dir, exist_ok=True)
        target = os.path.join(out_dir, name)
        with open(target, "wb") as f:
            f.write(b"x" * size)
        files.append(target)
    if not files:
        files = ["/tmp/demo.mp4"]
    if seen.get("dl_keep_progress_then_fail"):
        return json.dumps({"error": "模拟失败"})
    return json.dumps({"title": "Demo", "files": files})


def fake_rpc_echo(value):
    rpc_order.append(value)
    return {"value": value, "thread": threading.get_ident()}


def fake_rpc_slow(value):
    rpc_gate.wait(3)
    rpc_order.append(value)
    return {"value": value}


def fake_rpc_fail():
    raise RuntimeError("rpc boom")


def fake_resume_token(key, choice):
    seen["resume_token"] = (key, choice)
    if key == "parse:demo" and choice == "choice-video":
        return json.dumps([1, 42, "sig", "fmt"])
    return ""


def fake_video_resume(token, out_dir, cb):
    seen["video_resume"] = (token, out_dir)
    if token == "restart":
        return json.dumps({"key": "parse:resumed", "choice": "choice-video", "restart": True})
    if token == "bad":
        return json.dumps({"error": "找不到对应的解析记录"})
    cb.on_progress(0, 0, 0, "核对原链接与恢复凭据…")
    return json.dumps({"key": "parse:resumed", "choice": "choice-video", "restart": False})


def fake_clip_prepare(key, index, start, end, out_dir, cb):
    seen["clip_prepare"] = (key, index, start, end, out_dir)
    return json.dumps({
        "title": "Demo", "tag": "t", "index": 1, "choice": "choice-video",
        "ext": "mp4", "note": "n", "cover": False,
        "streams": [{"kind": "video", "id": 7, "size": 12}],
    })


def fake_clip_read(n, start, end):
    seen["clip_read"] = (n, start, end)
    if n == 9:
        raise RuntimeError("clip read failed")
    return b"abc123"[start:end]


def fake_clip_error(n):
    return json.dumps({"error": "net down", "whole": False})


def fake_clip_close(n):
    seen.setdefault("clip_close", []).append(n)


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
    ab.video_resume_token = fake_resume_token
    ab.video_resume = fake_video_resume
    ab.clip_prepare = fake_clip_prepare
    ab.clip_read = fake_clip_read
    ab.clip_error = fake_clip_error
    ab.clip_close = fake_clip_close
    return ab


class FakeSite:
    def __init__(self, key, name, url, domains, use=""):
        self.key, self.name, self.url = key, name, url
        self.domains, self.use = domains, use


def load_bridge():
    sys.modules["android_bridge"] = make_fake_ab()
    site_login = types.SimpleNamespace(
        SITES=[FakeSite("bili", "Bilibili", "https://passport.bilibili.com", ["bilibili.com"], "video"),
               FakeSite("pixiv", "Pixiv", "https://accounts.pixiv.net", ["pixiv.net"], "gallery")],
        COMMON={"bili"},
        status=lambda: {"bili": True},
        get=lambda key: next((s for s in site_login.SITES if s.key == key), None),
    )
    sys.modules["app"] = types.SimpleNamespace(
        branding=types.SimpleNamespace(VERSION="test"),
        site_login=site_login,
        login_check=types.SimpleNamespace(),
    )
    sys.modules["app.site_login"] = site_login
    sys.modules["app.login_check"] = sys.modules["app"].login_check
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


def wait_task_event(bridge, name, task_id, timeout=3.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        for i, ev in enumerate(pending):
            if ev.get("event") == name and ev.get("task_id") == task_id:
                return pending.pop(i)
        reply = invoke(bridge, "poll")
        assert reply["ok"]
        pending.extend(reply["events"])
        time.sleep(0.02)
    raise AssertionError("timeout waiting for " + name + " task=" + task_id)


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
        # R5: resume token / true-resume worker / explicit resume errors and validation.
        assert invoke(bridge, "resume_token", {"choice": "choice-video"})["ok"] is False
        assert invoke(bridge, "resume_token", {"key": "parse:demo", "extra": 1})["ok"] is False
        token_reply = invoke(bridge, "resume_token", {"key": "parse:demo", "choice": "choice-video"})
        assert token_reply == {"ok": True, "token": '[1, 42, "sig", "fmt"]'}, token_reply
        assert seen["resume_token"] == ("parse:demo", "choice-video")
        assert invoke(bridge, "resume_token", {"key": "parse:demo", "choice": "other"})["token"] == ""
        checks += 1
        assert invoke(bridge, "resume_download", {})["ok"] is False
        assert invoke(bridge, "resume_download", {"token": "bad", "bogus": True})["ok"] is False
        assert invoke(bridge, "resume_download", {"token": "bad", "task_id": "t-bad"})["ok"] is True
        bad_resume = wait_event(bridge, "error")
        assert bad_resume["phase"] == "resume" and bad_resume["task_id"] == "t-bad"
        assert "找不到对应的解析记录" in bad_resume["message"] and bad_resume["restart"] is False
        checks += 1
        resume_dir = pathlib.Path(tmp) / "resume-real"
        resume_dir.mkdir(parents=True)
        (resume_dir / "existing.part").write_bytes(b"x")
        assert invoke(bridge, "resume_download", {
            "token": "restart", "out_dir": str(resume_dir), "task_id": "t-restart-err"
        })["ok"] is True
        restart_err = wait_event(bridge, "error")
        assert restart_err["phase"] == "resume" and restart_err["restart"] is True
        assert "保留原文件" in restart_err["message"], restart_err
        assert (resume_dir / "existing.part").read_bytes() == b"x"
        checks += 1
        resume_ok_dir = pathlib.Path(tmp) / "resume-ok"
        assert invoke(bridge, "resume_download", {
            "token": "tok", "out_dir": str(resume_ok_dir), "task_id": "t-resume",
            "want_subs": False, "choice": "choice-video", "index": 1,
        })["ok"] is True
        resumed = wait_event(bridge, "download_done")
        assert resumed["task_id"] == "t-resume" and resumed["data"]["resumed"] is False, resumed
        assert resumed["data"]["resumeMode"] == "new_directory", resumed
        assert resumed["data"]["key"] == "parse:resumed" and resumed["data"]["choice"] == "choice-video"
        assert seen["video_resume"] == ("tok", str(resume_ok_dir))
        assert seen["download"][0] == "parse:resumed" and resumed["data"]["task_dir"] == str(resume_ok_dir)
        assert "parse:resumed" in bridge.STATE["keys"] and bridge.STATE["pins"].get("t-resume") == "parse:resumed"
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-resume"}) == {"ok": True}
        checks += 1
        # R5: clip lifecycle over the whitelisted JSON bridge, with bounded Base64 reads.
        assert invoke(bridge, "clip_prepare", {"key": "parse:resumed"})["ok"] is False
        clip_ack = invoke(bridge, "clip_prepare", {
            "key": "parse:resumed", "index": "choice-video", "start": 1.5, "end": 8,
            "out_dir": str(pathlib.Path(tmp) / "clip"), "request_id": "clip-1"
        })
        assert clip_ack == {"ok": True}, clip_ack
        clip_ev = wait_event(bridge, "clip_ready")
        assert clip_ev["request_id"] == "clip-1" and clip_ev["data"]["streams"][0]["id"] == 7
        assert seen["clip_prepare"][1] == "choice-video" and seen["clip_prepare"][2:4] == (1.5, 8.0)
        checks += 1
        assert invoke(bridge, "clip_read", {"id": 7, "start": 0, "end": 3}) == {
            "ok": True, "length": 3, "data": "YWJj"}
        assert invoke(bridge, "clip_read", {"id": 7, "start": 3, "end": 1})["ok"] is False
        assert invoke(bridge, "clip_read", {"id": 7, "start": 0, "end": 2 * 1024 * 1024 + 1})["ok"] is False
        bad_read = invoke(bridge, "clip_read", {"id": 9, "start": 0, "end": 2})
        assert bad_read["ok"] is False and "clip read failed" in bad_read["error"], bad_read
        err_reply = invoke(bridge, "clip_error", {"id": 7})
        assert err_reply["ok"] is True and json.loads(err_reply["error"])["whole"] is False
        assert invoke(bridge, "clip_close", {"id": 7}) == {"ok": True} and seen["clip_close"] == [7]
        checks += 1
        # R5.1: reparse matches stable work identity + exact original option signature.
        seen.update({"dl_first_done": 0, "dl_create": [], "dl_cancelled": False})
        seen.pop("dl_return_existing", None)
        out_multi = pathlib.Path(tmp) / "r51-multi"
        out_multi.mkdir(parents=True)
        keep = out_multi / "keep.part"
        keep.write_bytes(b"keep")
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(out_multi),
            "reparse_url": "https://example.test/multi", "choice": "c-high", "tag": "same",
            "video_key": "vk-target", "title": "Target", "platform": "Test", "uploader": "u",
            "duration": 60, "want_subs": True, "task_id": "t-r51-multi",
        }) == {"ok": True}
        done = wait_task_event(bridge, "download_done", "t-r51-multi")
        assert seen["download"] == ("parse:target", "c-high", True, ""), seen.get("download")
        assert done["data"]["choice"] == "c-high" and done["data"]["index"] == 1
        assert done["data"]["resumeMode"] == "reparse" and done["data"]["resumed"] is False
        assert keep.read_bytes() == b"keep"
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-r51-multi"}) == {"ok": True}
        checks += 1
        # Option order changes: exact signature wins over old index and duplicate tag.
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(pathlib.Path(tmp) / "r51-reorder"),
            "reparse_url": "https://example.test/reorder", "choice": "c-low", "tag": "hd",
            "video_key": "vk-target", "want_subs": False, "task_id": "t-r51-reorder",
        }) == {"ok": True}
        done = wait_task_event(bridge, "download_done", "t-r51-reorder")
        assert seen["download"][0] == "parse:reorder" and seen["download"][1] == "c-low"
        assert done["data"]["index"] == 1 and done["data"]["choice"] == "c-low"
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-r51-reorder"}) == {"ok": True}
        checks += 1
        # Original tier disappeared: refuse, keep files, never call download.
        out_changed = pathlib.Path(tmp) / "r51-changed"
        out_changed.mkdir(parents=True)
        partial = out_changed / "progress.part"
        partial.write_bytes(b"partial-data")
        dl_before = len(seen.get("downloads", []))
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(out_changed),
            "reparse_url": "https://example.test/changed", "choice": "c-high", "tag": "hd",
            "video_key": "vk-target", "want_subs": False, "task_id": "t-r51-changed",
        }) == {"ok": True}
        err = wait_task_event(bridge, "error", "t-r51-changed")
        assert err.get("reselect") is True and err.get("reason") == "option_changed", err
        assert "保留进度" in err["message"] and "重新选择" in err["message"]
        assert len(seen.get("downloads", [])) == dl_before
        assert partial.read_bytes() == b"partial-data"
        checks += 1
        # Duplicate tag with different signatures and missing saved identity/choice are ambiguous.
        for task_id, url, extra, reason in [
            ("t-r51-tag", "/tagonly", {"tag": "same", "choice": ""}, "option_ambiguous"),
            ("t-r51-old-multi", "/multi", {}, "video_ambiguous"),
        ]:
            payload = {"key": "", "index": 0, "out_dir": str(pathlib.Path(tmp) / task_id),
                       "reparse_url": "https://example.test" + url, "video_key": "vk-target",
                       "want_subs": False, "task_id": task_id}
            if task_id == "t-r51-old-multi":
                payload.pop("video_key")
            payload.update(extra)
            assert invoke(bridge, "download", payload) == {"ok": True}
            err = wait_task_event(bridge, "error", task_id)
            assert err.get("reselect") is True and err.get("reason") == reason, (task_id, err)
            assert len(seen.get("downloads", [])) == dl_before
        checks += 1
        # Original video gone: refuse and preserve directory.
        out_gone = pathlib.Path(tmp) / "r51-gone"
        out_gone.mkdir(parents=True)
        (out_gone / "old.part").write_bytes(b"old")
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(out_gone),
            "reparse_url": "https://example.test/gone", "choice": "c-other", "tag": "hd",
            "video_key": "vk-target", "want_subs": False, "task_id": "t-r51-gone",
        }) == {"ok": True}
        err = wait_task_event(bridge, "error", "t-r51-gone")
        assert err.get("reselect") is True and err.get("reason") == "video_missing", err
        assert (out_gone / "old.part").read_bytes() == b"old"
        assert len(seen.get("downloads", [])) == dl_before
        checks += 1
        # Legacy task without choice/identity still works when unambiguous (single video+option).
        assert invoke(bridge, "download", {
            "key": "", "index": 0, "out_dir": str(pathlib.Path(tmp) / "r51-legacy"),
            "reparse_url": "https://example.test/legacy", "want_subs": False, "task_id": "t-r51-legacy",
        }) == {"ok": True}
        done = wait_task_event(bridge, "download_done", "t-r51-legacy")
        assert seen["download"][0] == "parse:legacy" and seen["download"][1] == "legacy-choice"
        assert done["data"]["choice"] == "legacy-choice" and done["data"]["index"] == 0
        assert invoke(bridge, "unpin_task_key", {"task_id": "t-r51-legacy"}) == {"ok": True}
        checks += 1
        # R5.1: resume evidence distinguishes real byte reuse from unproven/redownload/unknown.
        def run_resume(task_id, out_dir, token="tok"):
            assert invoke(bridge, "resume_download", {
                "token": token, "out_dir": str(out_dir), "task_id": task_id,
                "want_subs": False, "choice": "choice-video", "index": 0,
            }) == {"ok": True}

        out_empty = pathlib.Path(tmp) / "r51-ev-empty"
        seen.update({"dl_first_done": 0, "dl_create": [], "dl_cancelled": False})
        seen.pop("dl_return_existing", None)
        run_resume("t-r51-ev-empty", out_empty)
        done = wait_task_event(bridge, "download_done", "t-r51-ev-empty")
        assert done["data"]["resumed"] is False and done["data"]["resumeMode"] == "new_directory", done
        invoke(bridge, "unpin_task_key", {"task_id": "t-r51-ev-empty"})
        checks += 1
        out_bytes = pathlib.Path(tmp) / "r51-ev-bytes"
        out_bytes.mkdir(parents=True)
        (out_bytes / "part.bin").write_bytes(b"abc")
        seen.update({"dl_first_done": 3, "dl_create": [("part.bin", 6)]})
        run_resume("t-r51-ev-bytes", out_bytes)
        done = wait_task_event(bridge, "download_done", "t-r51-ev-bytes")
        assert done["data"]["resumed"] is True and done["data"]["resumeMode"] == "resumed_bytes", done
        invoke(bridge, "unpin_task_key", {"task_id": "t-r51-ev-bytes"})
        checks += 1
        out_redl = pathlib.Path(tmp) / "r51-ev-redownload"
        out_redl.mkdir(parents=True)
        (out_redl / "part.bin").write_bytes(b"abc")
        seen.update({"dl_first_done": 0, "dl_create": [("part.bin", 4)]})
        run_resume("t-r51-ev-redownload", out_redl)
        done = wait_task_event(bridge, "download_done", "t-r51-ev-redownload")
        assert done["data"]["resumed"] is False and done["data"]["resumeMode"] == "redownloaded", done
        invoke(bridge, "unpin_task_key", {"task_id": "t-r51-ev-redownload"})
        checks += 1
        out_done = pathlib.Path(tmp) / "r51-ev-existing"
        out_done.mkdir(parents=True)
        (out_done / "final.bin").write_bytes(b"12345")
        seen.update({"dl_first_done": 0, "dl_create": [], "dl_return_existing": ["final.bin"]})
        run_resume("t-r51-ev-existing", out_done)
        done = wait_task_event(bridge, "download_done", "t-r51-ev-existing")
        assert done["data"]["resumed"] is True and done["data"]["resumeMode"] == "resumed_existing", done
        invoke(bridge, "unpin_task_key", {"task_id": "t-r51-ev-existing"})
        checks += 1
        out_unknown = pathlib.Path(tmp) / "r51-ev-unknown"
        out_unknown.mkdir(parents=True)
        (out_unknown / "part.bin").write_bytes(b"abc")
        seen.update({"dl_first_done": 0, "dl_create": []})
        seen.pop("dl_return_existing", None)
        run_resume("t-r51-ev-unknown", out_unknown)
        done = wait_task_event(bridge, "download_done", "t-r51-ev-unknown")
        assert done["data"]["resumed"] is False and done["data"]["resumeMode"] == "unknown", done
        invoke(bridge, "unpin_task_key", {"task_id": "t-r51-ev-unknown"})
        checks += 1
        out_cancel = pathlib.Path(tmp) / "r51-ev-cancel"
        out_cancel.mkdir(parents=True)
        (out_cancel / "part.bin").write_bytes(b"abc")
        seen["waiting"] = threading.Event()
        seen["gate"] = threading.Event()
        seen["cancel_on_progress"] = True
        seen.update({"dl_first_done": 0, "dl_create": []})
        run_resume("t-r51-ev-cancel", out_cancel)
        assert seen["waiting"].wait(2)
        assert invoke(bridge, "cancel", {"mode": "pause"}) == {"ok": True}
        seen["gate"].set()
        paused = wait_task_event(bridge, "paused", "t-r51-ev-cancel")
        assert paused["data"]["resumed"] is False and paused["data"]["resumeMode"] == "cancelled", paused
        seen["cancel_on_progress"] = False
        checks += 1
        # Failed resume stays an explicit failure (never marked resumed).
        run_resume("t-r51-ev-fail", pathlib.Path(tmp) / "r51-ev-fail", token="bad")
        err = wait_task_event(bridge, "error", "t-r51-ev-fail")
        assert err.get("phase") == "resume" and "找不到对应的解析记录" in err["message"], err
        checks += 1
        # R5: site login metadata comes from app.site_login, with no cookie values.
        sites = invoke(bridge, "login_sites")
        assert sites["ok"] is True and sites["schemaVersion"] == 1 and sites["source"] == "app.site_login"
        assert [s["site"] for s in sites["sites"]] == ["bili", "pixiv"]
        bili = sites["sites"][0]
        assert bili["common"] is True and bili["logged_in"] is True and bili["domains"] == ["bilibili.com"]
        assert sites["sites"][1]["common"] is False and sites["sites"][1]["logged_in"] is False
        checks += 1
        caps = invoke(bridge, "runtime_caps")
        assert caps["ok"] is True and caps["schemaVersion"] == 1 and caps["protocol"] == "ohos-bridge-v1"
        assert "video_resume_token" in caps["whitelist"]["call"]
        assert all(n in caps["whitelist"]["rpc"] for n in ("cookies_import", "save_bilibili_cookies"))
        assert {"playlet", "private_pick"} <= set(caps["parseParams"])
        assert {"playlet", "private_pick", "choice", "tag", "reparse_url"} <= set(caps["downloadParams"])
        assert caps["resume"] == {"token": True, "download": True}
        assert caps["clip"] == {"prepare": True, "readBase64": True, "maxChunkBytes": 2097152}
        assert len(caps["loginSites"]) == 2 and caps["loginSitesSource"] == "app.site_login"
        checks += 1
        # R5: runtime zip ships the upstream site_login module (and current bridge).
        import zipfile
        with zipfile.ZipFile(ROOT / "entry/src/main/resources/rawfile/python312.zip") as z:
            names = set(z.namelist())
            assert "lib/python3.12/site-packages/app/site_login.py" in names
            assert ("lib/python3.12/site-packages/bridge.py" in names)
            assert z.read("lib/python3.12/site-packages/app/site_login.py") == (
                ROOT / "app/site_login.py").read_bytes()
        checks += 1
    print(f"OK: bridge contract checks passed ({checks})")


if __name__ == "__main__":
    main()
