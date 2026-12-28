#!/usr/bin/env python3
"""Offline tests for the HarmonyOS-only yt-dlp speed-limit bridge patch."""
import importlib.util
import json
import pathlib
import sys
import tempfile
import types

ROOT = pathlib.Path(__file__).resolve().parent.parent


def load_bridge():
    app_pkg = types.ModuleType("app")
    app_pkg.__path__ = []
    app_pkg.branding = types.SimpleNamespace(VERSION="test")
    core_mod = types.ModuleType("app.core")
    core_mod.__path__ = []
    options_mod = types.ModuleType("app.core.options")
    options_mod.base_options = lambda settings, logger: {"format": "demo"}
    core_mod.base_options = options_mod.base_options
    core_mod.options = options_mod
    app_pkg.core = core_mod
    sys.modules["app"] = app_pkg
    sys.modules["app.core"] = core_mod
    sys.modules["app.core.options"] = options_mod

    bd = types.ModuleType("bridge_download")
    bd._is_direct = lambda f: True
    sys.modules["bridge_download"] = bd

    ab = types.ModuleType("android_bridge")
    ab._connections = 8
    ab.init = lambda files, cache: None
    ab.set_media_caps = lambda caps: None

    def set_connections(n):
        ab._connections = n

    ab.set_connections = set_connections
    ab.set_codec_pref = lambda v: None
    ab.set_show_hdr = lambda v: None
    sys.modules["android_bridge"] = ab

    spec = importlib.util.spec_from_file_location("bridge_speed_under_test", ROOT / "python/bridge.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod, ab, bd, core_mod, options_mod


def invoke(bridge, method, payload=None):
    return json.loads(bridge.invoke(method, "" if payload is None else json.dumps(payload)))


def main():
    bridge, ab, bd, core_mod, options_mod = load_bridge()
    with tempfile.TemporaryDirectory() as tmp:
        files = str(pathlib.Path(tmp) / "files")
        init = invoke(bridge, "init", {
            "files_dir": files, "cache_dir": files + "/cache",
            "connections": 6, "codec_pref": "compat", "show_hdr": True,
            "speed_limit_kb": 512,
        })
        assert init == {"ok": True}, init
        assert bridge.SPEED_PATCHED is True
        assert ab._connections == 1, ab._connections
        assert bridge.STATE["connections"] == 6
        assert bd._is_direct({"url": "https://x"}) is False
        assert core_mod.base_options(None, None)["ratelimit"] == 512 * 1024
        assert options_mod.base_options(None, None)["ratelimit"] == 512 * 1024

        changed = invoke(bridge, "call", {"name": "set_connections", "args": {"n": 10}})
        assert changed["ok"] is True, changed
        assert bridge.STATE["connections"] == 10 and ab._connections == 1

        off = invoke(bridge, "set_speed_limit", {"speed_limit_kb": 0})
        assert off["ok"] is True and off["speed_limit_kb"] == 0, off
        assert ab._connections == 10, ab._connections
        assert bd._is_direct({"url": "https://x"}) is True
        assert "ratelimit" not in core_mod.base_options(None, None)

        on = invoke(bridge, "set_speed_limit", {"speed_limit_kb": 1024})
        assert on["ok"] is True and on["speed_limit_kb"] == 1024, on
        assert ab._connections == 1
        assert bd._is_direct({"url": "https://x"}) is False
        assert core_mod.base_options(None, None)["ratelimit"] == 1024 * 1024

        neg = invoke(bridge, "set_speed_limit", {"speed_limit_kb": -3})
        assert neg["speed_limit_kb"] == 0 and ab._connections == 10
    print("OK: speed limit checks passed (global yt-dlp cap, direct bypass, connection restore)")


if __name__ == "__main__":
    main()
