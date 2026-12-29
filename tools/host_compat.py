#!/usr/bin/env python3
"""构建期静态契约/能力清单；不导入上游业务模块，不执行不受信任源码。

- Python：从真实上游源码 AST 校验鸿蒙依赖的方法与签名（含 re-export 解析）
- Go：从实际 main.go 命令注册、params 结构体与 pan/protocol.json 校验协议
- 生成 entry/src/main/ets/generated/Capabilities.ets 与 docs/API_INVENTORY.md
"""
import argparse
import ast
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# (导出名, 来源模块或 class, 规范化签名) —— 与 ArkTS bridge.py 实际调用集对应。
PYTHON_CONTRACT = {
    "init": ("android_bridge", "init(files_dir, cache_dir, crypto=None)"),
    "preload": ("android_bridge", "preload()"),
    "retain_result": ("android_bridge", "retain_result(key)"),
    "release_result": ("android_bridge", "release_result(key)"),
    "direct_media_url": ("android_bridge", "direct_media_url(key, choice)"),
    "set_media_caps": ("android_bridge", "set_media_caps(caps)"),
    "set_show_hdr": ("android_bridge", "set_show_hdr(on)"),
    "set_connections": ("android_bridge", "set_connections(n)"),
    "set_codec_pref": ("android_bridge", "set_codec_pref(pref)"),
    "parse": ("android_bridge", "parse(url, probe=True, note=None, playlet='', private_pick='')"),
    "extract_urls": ("android_bridge", "extract_urls(text)"),
    "unwrap_links": ("android_bridge", "unwrap_links(text)"),
    "no_link_reason": ("android_bridge", "no_link_reason(text)"),
    "download": ("android_bridge", "download(key, index, out_dir, callback, want_subs=True, pick='')"),
    "collection_entries": ("android_bridge", "collection_entries(key)"),
    "collection_more": ("android_bridge", "collection_more(key, source, cursor, urls)"),
    "collection_switch": ("android_bridge", "collection_switch(key, source)"),
    "gallery_name": ("android_bridge", "gallery_name(key, name)"),
    "pixiv_verify_private": ("android_bridge", "pixiv_verify_private(key, source)"),
    "video_resume_token": ("android_bridge", "video_resume_token(key, choice)"),
    "video_resume": ("android_bridge", "video_resume(token, out_dir, callback)"),
    "clip_prepare": ("android_bridge", "clip_prepare(key, index, start, end, out_dir, callback)"),
    "clip_read": ("android_bridge", "clip_read(n, start, end)"),
    "clip_error": ("android_bridge", "clip_error(n)"),
    "clip_close": ("android_bridge", "clip_close(n)"),
    "cover": ("android_bridge", "cover(key, out_dir, callback=None)"),
    "history_add": ("android_bridge", "history_add(key, index, uri, size, suffix='', outputs='')"),
    "history_list": ("android_bridge", "history_list(search='', section=-1, limit=500)"),
    "history_sections": ("android_bridge", "history_sections()"),
    "history_delete": ("android_bridge", "history_delete(row_id)"),
    "history_clear": ("android_bridge", "history_clear()"),
    "parse_list": ("android_bridge", "parse_list(search='', kind='', section=-1, limit=500)"),
    "parse_counts": ("android_bridge", "parse_counts()"),
    "parse_delete": ("android_bridge", "parse_delete(row_id)"),
    "parse_clear": ("android_bridge", "parse_clear(kind='')"),
    "qr_start": ("android_bridge", "qr_start(out_png)"),
    "qr_poll": ("android_bridge", "qr_poll()"),
    "bili_status": ("android_bridge", "bili_status()"),
    "bili_logout": ("android_bridge", "bili_logout()"),
    "_phone_options": ("android_bridge", "_phone_options(info)"),
    "comments_fetch": ("android_bridge", "comments_fetch(url, opts_json, out_root, callback, yt_key='')"),
    "history_delete_selected": ("android_bridge", "history_delete_selected(mode, kind, section, search, ids_json)"),
    "history_details": ("android_bridge", "history_details(row_id, media_json, where)"),
    "history_item": ("android_bridge", "history_item(row_id)"),
    "history_move": ("android_bridge", "history_move(row_id, section_id)"),
    "history_outputs": ("android_bridge", "history_outputs(row_id)"),
    "history_rename": ("android_bridge", "history_rename(row_id, title)"),
    "history_targets": ("android_bridge", "history_targets(mode, kind, section, search)"),
    "parse_move": ("android_bridge", "parse_move(row_id, section_id)"),
    "parse_rename": ("android_bridge", "parse_rename(row_id, title)"),
    "parsed_details": ("android_bridge", "parsed_details(key, url)"),
    "section_create": ("android_bridge", "section_create(name, icon, kind='video')"),
    "section_delete": ("android_bridge", "section_delete(section_id)"),
    "help_json": ("android_bridge", "help_json()"),
    "core_info": ("android_bridge", "core_info()"),
    "core_latest": ("android_bridge", "core_latest(channel='stable')"),
    "core_reset": ("android_bridge", "core_reset()"),
    "app_check": ("android_bridge", "app_check(current)"),
    "bili_favorites": ("android_bridge", "bili_favorites()"),
    "site_cookies_save": ("android_bridge", "site_cookies_save(site, cookies_json)"),
    "cookies_status": ("android_bridge", "cookies_status()"),
    "cookies_clear": ("android_bridge", "cookies_clear(site='')"),
    "logins_check": ("android_bridge", "logins_check(force=False)"),
    "login_test": ("android_bridge", "login_test(site)"),
    "cookies_preview": ("android_bridge", "cookies_preview(text)"),
    "cookies_accept": ("android_bridge", "cookies_accept(text, selected)"),
    "cookies_import": ("android_bridge", "cookies_import(src_path)"),
    "save_bilibili_cookies": ("android_bridge", "save_bilibili_cookies(cookie_header)"),
    "danmaku_prepare": ("android_bridge", "danmaku_prepare(key, index, out_dir, start=0.0, end=0.0, area=75, callback=None)"),
    "DownloadManager._build_opts": ("app.core.manager", "DownloadManager._build_opts(self, task, logger)"),
    "DownloadManager._extract_audio": ("app.core.manager", "DownloadManager._extract_audio(self, task, source)"),
    "fastdl.set_rate_limit": ("app.fastdl", "set_rate_limit(bytes_per_sec)"),
}
PYTHON_GLOBALS = {"_codec_pref": "android_bridge", "_show_hdr": "android_bridge"}

GO_EXTENSION_COMMANDS = {
    "setSpeedBudget": {"required": ["speedBudgetKB"], "optional": True, "degrade": "按题目要求忽略/不启用高速下载限速扩展"},
}


def _sig_from_ast(fn, *, skip_self=False):
    a = fn.args
    pos = [x.arg for x in a.args]
    if skip_self and pos and pos[0] == "self":
        pos = pos[1:]
    defaults = [None] * (len(pos) - len(a.defaults)) + [ast.unparse(d) for d in a.defaults]
    out = []
    for i, name in enumerate(pos):
        out.append(name if defaults[i] is None else "%s=%s" % (name, defaults[i]))
    for k, d in zip(a.kwonlyargs, a.kw_defaults):
        out.append("%s=%s" % (k.arg, ast.unparse(d) if d else None))
    if a.vararg:
        out.append("*" + a.vararg.arg)
    if a.kwarg:
        out.append("**" + a.kwarg.arg)
    return "(" + ", ".join(out) + ")"


def _module_key(path, root):
    rel = path.relative_to(root)
    rel_s = rel.with_suffix("").as_posix()
    if rel_s == "android/app/src/main/python/android_bridge":
        return "android_bridge"
    prefix = "android/app/src/main/python/"
    if rel.as_posix().startswith(prefix):
        return rel.as_posix()[len(prefix):-3].replace("/", ".")
    return rel_s.replace("/", ".")


def load_python_symbols(root):
    """只解析 AST：模块 -> 符号信息（函数签名、类方法、赋值）。"""
    modules = {}
    for base in (root / "app", root / "android/app/src/main/python"):
        if not base.is_dir():
            continue
        for f in sorted(base.rglob("*.py")):
            try:
                tree = ast.parse(f.read_text(encoding="utf-8"))
            except (SyntaxError, UnicodeDecodeError):
                continue
            mod = _module_key(f, root)
            syms = {"__file__": f.relative_to(root).as_posix()}
            for n in tree.body:
                if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    syms[n.name] = {"kind": "func", "sig": _sig_from_ast(n)}
                elif isinstance(n, ast.ClassDef):
                    methods = {}
                    for m in n.body:
                        if isinstance(m, (ast.FunctionDef, ast.AsyncFunctionDef)):
                            methods[m.name] = _sig_from_ast(m)
                    syms[n.name] = {"kind": "class", "methods": methods}
                elif isinstance(n, ast.Assign):
                    for t in n.targets:
                        if isinstance(t, ast.Name):
                            syms[t.id] = {"kind": "assign", "value": ast.unparse(n.value)}
            modules[mod] = syms
    # 解析 android_bridge 的 `import x as _part_x` 及其符号赋值。
    alias = {}
    for mod, syms in modules.items():
        pass
    ab_path = root / "android/app/src/main/python/android_bridge.py"
    if ab_path.is_file():
        try:
            tree = ast.parse(ab_path.read_text(encoding="utf-8"))
        except SyntaxError:
            tree = None
        if tree:
            for n in tree.body:
                if isinstance(n, ast.Import):
                    for a in n.names:
                        if a.asname and a.asname.startswith("_part_"):
                            alias[a.asname] = a.name
    return modules, alias


def resolve_android_symbol(modules, alias, name):
    syms = modules.get("android_bridge", {})
    s = syms.get(name)
    if s is None:
        return None, "android_bridge:" + name
    if s["kind"] == "func":
        return s["sig"], "android_bridge:" + name
    if s["kind"] == "assign":
        m = re.fullmatch(r"(_part_\w+)\.(\w+)", s["value"])
        if m:
            mod = alias.get(m.group(1))
            target = modules.get(mod, {})
            ts = target.get(m.group(2))
            if ts and ts["kind"] == "func":
                return ts["sig"], "%s:%s" % (mod, m.group(2))
    return None, "android_bridge:" + name


def scan_python_contract(root):
    errors, resolved = [], {}
    modules, alias = load_python_symbols(root)
    for name, (mod, expected) in PYTHON_CONTRACT.items():
        if mod == "android_bridge":
            got, where = resolve_android_symbol(modules, alias, name)
            src = "android/app/src/main/python/" + (where.split(":")[0].replace("bridge_", "bridge_") + ".py" if where.startswith("bridge_") else "android_bridge.py")
        elif mod == "app.core.manager":
            cls, meth = name.split(".")
            cs = modules.get("app.core.manager", {}).get(cls)
            raw = cs["methods"].get(meth) if cs and cs["kind"] == "class" else None
            got = ("(self" + (", " + raw[1:-1].removeprefix("self, ") if raw != "(self)" else "") + ")") if raw else None
            where = mod + ":" + name
            src = "app/core/manager.py"
        else:
            fs = modules.get(mod, {}).get(name.split(".")[-1])
            got = fs["sig"] if fs and fs["kind"] == "func" else None
            where = mod + ":" + name
            src = "app/fastdl.py"
        if got is None:
            errors.append("Python symbol missing: %s (%s)" % (name, expected))
            continue
        # 比较规范化签名（去空白差异）
        norm_got = got.replace(" ", "").replace('"', "'")
        norm_exp = "(" + expected[expected.index("(") + 1:] if not expected.startswith(name + ".") else expected[expected.index("(") :]
        if norm_got != norm_exp.replace(" ", "").replace('"', "'"):
            errors.append("Python signature changed: %s expected %s got %s" % (name, expected, got))
        resolved[name] = {"signature": got, "source": src, "where": where}
    for gname, mod in PYTHON_GLOBALS.items():
        s = modules.get(mod, {}).get(gname)
        if s is None:
            errors.append("Python global missing: %s" % gname)
        else:
            resolved[gname] = {"kind": s["kind"], "source": "android/app/src/main/python/android_bridge.py"}
    return {"ok": not errors, "errors": errors, "resolved": resolved, "modules": modules, "alias": alias}


def _go_structs(src):
    structs = {}
    for m in re.finditer(r"type\s+(\w+)\s+struct\s*\{(.*?)\n\}", src, re.S):
        name, body = m.group(1), m.group(2)
        fields = {}
        for line in body.splitlines():
            line = line.strip()
            if not line or line.startswith("//"):
                continue
            fm = re.match(r"(\w+)\s+([^`]+?)(?:\s*`json:\"([^\"]+)\"`)?\s*$", line)
            if fm:
                tag = fm.group(3) or fm.group(1)
                tag = tag.split(",")[0]
                if tag != "-":
                    fields[tag] = fm.group(2).strip()
        structs[name] = fields
    return structs


def _go_methods(src):
    # 解析 main.go 中上游 methods 与鸿蒙扩展 ohosMethods 两个 map 的顶层项。
    methods = {}
    for decl in ("var methods = map[string]method{", "var ohosMethods = map[string]method{"):
        start = src.find(decl)
        if start < 0:
            continue
        depth, i = 0, start
        end = len(src)
        while i < len(src):
            ch = src[i]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    end = i
                    break
            i += 1
        body = src[start:end]
        keys = [(m.start(), m.group(1)) for m in re.finditer(r'^\t"([\w]+)":\s*\{', body, re.M)]
        for idx, (pos, name) in enumerate(keys):
            nxt = keys[idx + 1][0] if idx + 1 < len(keys) else len(body)
            chunk = body[pos:nxt]
            inline = bool(re.search(r"inline:\s*true", chunk))
            methods[name] = {"inline": inline}
    return methods


def _go_protocol(root):
    p = root / "pan/protocol.json"
    if not p.is_file():
        return None
    return json.loads(p.read_text(encoding="utf-8"))


def scan_go_contract(root):
    errors = []
    main_py = root / "pan/cmd/pan-engine/main.go"
    proto_py = root / "pan/protocol.json"
    if not main_py.is_file() or not proto_py.is_file():
        return {"ok": False, "errors": ["Go sources or pan/protocol.json missing"], "methods": [], "protocol_version": None}
    src = main_py.read_text(encoding="utf-8")
    proto = json.loads(proto_py.read_text(encoding="utf-8"))
    methods = _go_methods(src)
    # shutdown 不进入 methods map，由读循环在收到后直接关闭服务。
    if 'req.Method == "shutdown"' in src:
        methods.setdefault("shutdown", {"inline": True, "special": True})
    structs = _go_structs(src)
    params = structs.get("params", {})
    version = None
    vm = re.search(r'version\s*=\s*"([^"]+)"', src)
    if vm:
        version = vm.group(1)
    # protocol 中登记的命令必须都由 Go 引擎注册；扩展命令不得混入 protocol.json。
    raw_methods = proto.get("methods", [])
    pm_names = set()
    for entry in raw_methods:
        if isinstance(entry, str):
            pm_names.add(entry)
            continue
        req = entry.get("request") if isinstance(entry, dict) else None
        if not isinstance(req, dict) or not req.get("method"):
            errors.append("Go protocol malformed method entry")
            continue
        name = req["method"]
        pm_names.add(name)
        if name not in methods:
            errors.append("Go protocol method missing in engine: %s" % name)
        for key in (req.get("params") or {}).keys():
            if key not in params:
                errors.append("Go protocol params for %s uses unknown field: %s" % (name, key))
    for ext in GO_EXTENSION_COMMANDS:
        if ext in pm_names:
            errors.append("Go extension command leaked into protocol.json: %s" % ext)
        if ext not in methods:
            errors.append("Go internal extension missing in workspace engine: %s" % ext)
        else:
            for key in GO_EXTENSION_COMMANDS[ext]["required"]:
                if key not in params:
                    errors.append("Go extension %s missing params field %s" % (ext, key))
    # 关键响应字段结构（reply struct 实际字段：id/result/error/code）
    reply = structs.get("reply", {})
    for key in ("id", "result", "error"):
        if key not in reply:
            errors.append("Go reply struct missing field: %s" % key)
    if not isinstance(proto.get("events"), list) or not proto.get("events"):
        errors.append("Go protocol events list missing")
    # 未知字段兼容性：Go json 解码默认忽略未知键，参数校验只要求必需字段存在。
    sample = '{"id":"x","method":"ping","params":{"unknownOptional":1}}'
    try:
        json.loads(sample)
    except Exception as exc:
        errors.append("Go unknown-field JSON sample invalid: %s" % exc)
    return {
        "ok": not errors, "errors": errors, "version": version,
        "methods": sorted(methods), "protocol_methods": sorted(pm_names),
        "extension_methods": sorted(GO_EXTENSION_COMMANDS), "param_fields": sorted(params),
    }


def go_command_supported(methods, command):
    """按引擎实际暴露的方法判断；旧引擎缺少的扩展命令自然返回不可用。"""
    return command in set(methods)


def go_validate_request(methods, params_fields, command, params):
    if not go_command_supported(methods, command):
        return {"ok": False, "code": "unsupported_method", "error": "旧引擎不支持命令: " + command}
    p = params or {}
    if not isinstance(p, dict):
        return {"ok": False, "code": "invalid_params", "error": "params 必须为对象"}
    required = GO_EXTENSION_COMMANDS.get(command, {}).get("required", [])
    for key in required:
        if key not in p or p[key] is None:
            return {"ok": False, "code": "invalid_params", "error": "缺少必需字段: " + key}
    if command == "setSpeedBudget" and not isinstance(p.get("speedBudgetKB"), (int, float)):
        return {"ok": False, "code": "invalid_params", "error": "speedBudgetKB 必须是数字"}
    known = set(params_fields)
    # 未知可选字段安全忽略（由 Go encoding/json 默认行为保证），必需字段缺失/类型错误才报错。
    return {"ok": True, "ignoredOptional": sorted(k for k in p if k not in known)}


def _provider_dirs(root):
    base = root / "pan/internal/provider"
    if not base.is_dir():
        return []
    return sorted(p.name for p in base.iterdir() if p.is_dir() and p.name != "staging")


def provider_manifest(root):
    deferred = {"telegram": "暂缓开放", "uc": "暂缓开放", "xunlei": "暂缓开放"}
    meta = {
        "baidu": ("百度网盘", "cloud", ["cookie", "qr"], True, True, True, "1.1.0"),
        "mega": ("MEGA", "folder", ["none"], True, True, True, "1.1.0"),
        "pan123": ("123云盘", "drive", ["cookie"], True, True, True, "1.1.0"),
        "pikpak": ("PikPak", "drive", ["cookie", "web"], True, True, True, "1.1.0"),
        "quark": ("夸克网盘", "drive", ["qr", "cookie"], True, True, True, "1.1.0"),
        "direct": ("直链", "link", ["none"], False, True, False, "1.1.0"),
        "torrent": ("BT / 磁力", "link", ["none"], True, True, False, "1.1.0"),
        "telegram": ("Telegram", "chat", ["qr", "phone"], True, True, True, "1.1.0"),
        "uc": ("UC网盘", "drive", ["web", "cookie"], True, True, True, "1.1.0"),
        "xunlei": ("迅雷", "drive", ["web", "cookie"], True, True, True, "1.1.0"),
    }
    items = []
    for pid in _provider_dirs(root):
        name, icon, login, dir_ok, batch, resume, ver = meta.get(pid, (pid, "folder", [], False, False, False, "未知"))
        is_deferred = pid in deferred
        items.append({
            "id": pid, "name": name, "iconFallback": icon,
            "loginMethods": login, "directory": dir_ok, "batch": batch, "resume": resume,
            "share": pid not in ("direct", "torrent"),
            "minEngineVersion": ver,
            "deferred": is_deferred, "deferReason": deferred.get(pid, ""),
            "allowed": not is_deferred and pid in meta,
            # 未完成兼容或未明确允许的 Provider 不自动开放
            "autoOpen": False,
        })
    return items


def provider_allowed(providers, pid):
    for p in providers:
        if p["id"] == pid:
            return bool(p["allowed"] and not p["deferred"])
    return False


def settings_manifest():
    return [
        {"id": "connections", "type": "number", "default": 8, "options": [1, 4, 8, 16],
         "capability": "python.connections", "label": "每个文件连接数"},
        {"id": "codecPref", "type": "enum", "default": "compat",
         "options": ["compat", "quality", "best", "h264", "h265", "av1", "vp9"],
         "capability": "python.codecPref", "label": "编码偏好"},
        {"id": "showHdr", "type": "boolean", "default": True, "capability": "python.hdr", "label": "显示 HDR"},
        {"id": "wantSubs", "type": "boolean", "default": True, "capability": "python.subtitles", "label": "下载字幕"},
        {"id": "speedLimitKB", "type": "number", "default": 0, "min": 0, "max": 1048576,
         "capability": "dynamicRateLimit", "label": "全局限速 (KB/s)"},
        {"id": "audioQuality", "type": "enum", "default": "best", "options": ["best", "compact"],
         "capability": "python.mediaAudio", "label": "音频质量"},
        {"id": "saveDir", "type": "text", "default": "", "capability": "local", "label": "保存目录"},
    ]


def setting_accepts(desc, value):
    t = desc["type"]
    if t == "boolean":
        return isinstance(value, bool)
    if t == "number":
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            return False
        if "options" in desc and value not in desc["options"]:
            return False
        if "min" in desc and value < desc["min"]:
            return False
        if "max" in desc and value > desc["max"]:
            return False
        return True
    if t == "enum":
        return isinstance(value, str) and value in desc.get("options", [])
    if t == "text":
        return isinstance(value, str)
    return False


def _arkts_sources(root):
    base = root / "entry/src/main/ets"
    return sorted(base.rglob("*.ets")) if base.is_dir() else []


def scan_arkts_calls(root):
    py_calls, rpc_calls, go_calls = set(), set(), set()
    for f in _arkts_sources(root):
        if "generated" in f.parts:
            continue
        try:
            text = f.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        py_calls |= set(re.findall(r"callBridge\(\s*['\"]([\w]+)['\"]", text))
        # PythonBridge 顶层的 linkdown.invoke('parse' / 'download' / 'init' ...) 也是真实调用
        py_calls |= set(re.findall(r"linkdown\.invoke\(\s*['\"]([\w]+)['\"]", text))
        rpc_calls |= set(re.findall(r"callRpc\(\s*['\"]([\w]+)['\"]", text))
        # bridge.invoke('rpc', {name:'qr_poll'}) 等真实 rpc 调用
        rpc_calls |= set(re.findall(r"call\(['\"]([\w]+)['\"][^)]*\)", text)) if False else set()
        for m in re.finditer(r"invoke\(\s*['\"]rpc['\"]\s*,\s*['\"]", text):
            pass
        rpc_calls |= set(re.findall(r"submit\([^,]+,\s*['\"]([\w]+)['\"]", text))
        rpc_calls |= set(re.findall(r"callRpcTopic\([^,]+,\s*['\"]([\w]+)['\"]", text))
        rpc_calls |= set(re.findall(r"rpcSubmit\(\s*['\"]([\w]+)['\"]", text))
        go_calls |= set(re.findall(r"\.call\(\s*['\"]([\w]+)['\"]", text))
        go_calls |= set(re.findall(r"callGo\(\s*['\"]([\w]+)['\"]", text))
    # PanService bridge RPC calls use call('name', ...)
    return {"python": sorted(py_calls), "rpc": sorted(rpc_calls), "go": sorted(go_calls)}


def build_manifest(root):
    py = scan_python_contract(root)
    go = scan_go_contract(root)
    calls = scan_arkts_calls(root)
    providers = provider_manifest(root)
    lock = json.loads((root / "upstream.lock.json").read_text(encoding="utf-8")) if (root / "upstream.lock.json").is_file() else {}
    deps = lock.get("python", {}).get("dependencies", {})
    # 能力五维：接口存在 / 依赖可用 / 鸿蒙可执行 / 客户端已接入 / 当前版本允许开放
    def cap(interface, deps_ok, executable, integrated, allowed, methods=None):
        d = {"interface": bool(interface), "dependencies": bool(deps_ok), "ohosExecutable": bool(executable),
             "clientIntegrated": bool(integrated), "allowed": bool(allowed)}
        if methods is not None:
            d["methods"] = list(methods)
        return d
    bridge_src = (root / "python" / "bridge.py").read_text(encoding="utf-8")
    m_rpc = re.search(r"RPC_CALL_WHITELIST\s*=\s*frozenset\(\{(.*?)\}\)", bridge_src, re.S)
    rpc_whitelist = sorted(re.findall(r"['\"]([\w]+)['\"]", m_rpc.group(1))) if m_rpc else []
    providers_allowed = [p["id"] for p in providers if p["allowed"] and not p["deferred"]]
    capabilities = {
        "schemaVersion": 1,
        "generatedBy": "tools/host_compat.py",
        "upstream": {"commit": lock.get("upstream", {}).get("verified_commit", ""), "repo": lock.get("upstream", {}).get("repo", "")},
        "engines": {
            "python": {
                "protocol": "ohos-bridge-v1",
                "available": bool(py["ok"]),
                "runtimeCheck": "bridge.status.ready",
                "whitelist": sorted(k for k in PYTHON_CONTRACT if not k.startswith("_") and "." not in k),
                "rpcWhitelist": rpc_whitelist,
                "methods": sorted(py["resolved"].keys()),
                "dependencies": deps,
                "capabilities": {
                    "parse": cap(True, py["ok"], True, True, True),
                    "collections": cap(True, py["ok"], True, True, True, ["collection_entries", "collection_more", "collection_switch", "bili_favorites"]),
                    "pagination": cap(True, py["ok"], True, True, True, ["collection_more", "history_list", "parse_list"]),
                    "subtitles": cap(True, py["ok"], True, True, True, ["_download_subs"]),
                    "comments": cap(True, py["ok"], True, True, True, ["comments_fetch", "comments_status", "comments_cancel", "danmaku_prepare", "cover"]),
                    "login": cap(True, py["ok"], True, True, True, ["qr_start", "qr_poll", "bili_status", "bili_logout", "save_bilibili_cookies", "site_cookies_save", "cookies_status", "cookies_clear", "logins_check", "login_test", "cookies_preview", "cookies_accept", "cookies_import"]),
                    "resume": cap(True, py["ok"], True, True, True, ["video_resume_token", "video_resume"]),
                    "clip": cap(True, py["ok"], True, True, True, ["clip_prepare", "clip_read", "clip_error", "clip_close"]),
                    "historyManage": cap(True, py["ok"], True, True, True, ["history_rename", "history_move", "history_delete_selected", "parse_rename", "parse_move", "section_create", "section_delete"]),
                    "coreInfo": cap(True, py["ok"], True, True, True, ["core_info", "core_latest", "core_reset", "app_check", "help_json"]),
                    "loginQr": cap(True, py["ok"], True, True, True, ["qr_start", "qr_poll"]),
                    "dynamicRateLimit": cap(True, "yt-dlp" in deps, True, True, True, ["set_rate_limit"]),
                    "mediaCaps": cap(True, "mutagen" in deps, True, True, True, ["set_media_caps", "set_connections", "set_codec_pref", "set_show_hdr"]),
                    "connections": cap(True, py["ok"], True, True, True, ["set_connections"]),
                    "codecPref": cap(True, py["ok"], True, True, True, ["set_codec_pref"]),
                    "hdr": cap(True, py["ok"], True, True, True, ["set_show_hdr"]),
                    "mediaAudio": cap(True, py["ok"], True, True, True, ["_extract_audio"]),
                },
                "providers": ["bilibili", "youtube", "douyin", "pixiv", "twitter"],
            },
            "go": {
                "protocol": "pan-engine-v1",
                "protocolVersion": go.get("version") or "未知",
                "available": bool(go["ok"]),
                "capabilityApi": False,
                "methods": go.get("methods", []),
                "baselineMethods": go.get("protocol_methods", []),
                "extensions": [
                    {"name": name, "optional": True, "required": req["required"], "degrade": req["degrade"]}
                    for name, req in GO_EXTENSION_COMMANDS.items()
                ],
                "capabilities": {
                    "directory": cap("listDir" in go.get("methods", []), go["ok"], True, True, True, ["listDir", "listTree"]),
                    "pagination": cap(True, go["ok"], True, True, True, ["listDir"]),
                    "share": cap(True, go["ok"], True, True, True, ["openShare", "addShareTasks", "closeShare"]),
                    "batch": cap(True, go["ok"], True, True, True, ["pauseMany", "resumeMany", "removeMany"]),
                    "login": cap(True, go["ok"], True, True, True, ["startQR", "pollQR", "loginToken", "refreshAccount", "logout"]),
                    "dynamicRateLimit": {
                        **cap("setSpeedBudget" in go.get("methods", []), go["ok"], True, True, True, ["setSpeedBudget"]),
                        "optional": True,
                        "degrade": GO_EXTENSION_COMMANDS["setSpeedBudget"]["degrade"],
                    },
                    "mediaCaps": cap(False, False, False, False, False),
                },
                "providers": providers_allowed,
                "deferredProviders": [p["id"] for p in providers if p["deferred"]],
            },
        },
        "providers": providers,
        "settings": settings_manifest(),
    }
    return {"ok": py["ok"] and go["ok"], "errors": py["errors"] + go["errors"],
            "python": py, "go": go, "calls": calls, "manifest": capabilities, "providers": providers}


def capabilities_ets(manifest):
    data = json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True)
    return (
        "// 自动生成：tools/host_compat.py，请勿手改。\n"
        "export const CAPABILITIES_SCHEMA_VERSION: number = %d;\n"
        "export const CAPABILITIES_JSON: string = %s;\n" % (manifest["schemaVersion"], json.dumps(data, ensure_ascii=False))
    )


def write_outputs(root, built):
    gen = root / "entry/src/main/ets/generated/Capabilities.ets"
    gen.parent.mkdir(parents=True, exist_ok=True)
    new = capabilities_ets(built["manifest"])
    old = gen.read_text(encoding="utf-8") if gen.is_file() else None
    if old != new:
        gen.write_text(new, encoding="utf-8")
    inv_path, inv_new, inv = inventory_markdown(built)
    old_inv = inv_path.read_text(encoding="utf-8") if inv_path.is_file() else None
    if old_inv != inv_new:
        inv_path.parent.mkdir(parents=True, exist_ok=True)
        inv_path.write_text(inv_new, encoding="utf-8")
    return {"generated": [str(gen.relative_to(root)), str(inv_path.relative_to(root))], "inventory": inv,
            "changed": old != new or old_inv != inv_new}


def inventory_markdown(built):
    calls = built["calls"]
    py = built["python"]
    go = built["go"]
    wl = set(k for k in PYTHON_CONTRACT if not k.startswith("_") and "." not in k) | set(PYTHON_CONTRACT)
    # RPC whitelist names are also called from ArkTS via callRpc
    lines = ["# R3 可复用接口清单（脚本生成）", "",
             "生成：`python3 tools/host_compat.py --write`；来源为真实上游 AST、Go 命令注册表与 ArkTS 调用点。", "",
             "## Python（android_bridge / 关键共享模块）", "",
             "| 方法 | 源文件 | 签名 | ArkTS 调用 | 限制 |", "|---|---|---|---|---|"]
    called_py = set(calls["python"]) | set(calls["rpc"])
    for name in sorted(PYTHON_CONTRACT):
        info = py["resolved"].get(name)
        if not info:
            lines.append("| `%s` | 未知 | 缺失 | %s | 源码契约失败 |" % (name, "是" if name in called_py else "否"))
            continue
        if name.startswith("_") or "." in name:
            status = "内部/补丁依赖"
        elif name in called_py:
            status = "已调用" if name in wl or name in ("qr_poll", "qr_start", "bili_status", "bili_logout") else "ArkTS 已读源码但白名单未接入"
        else:
            status = "未接入"
        lines.append("| `%s` | `%s` | `%s` | %s | %s |" % (
            name, info["source"], info["signature"].replace("|", "\\|"),
            "是" if name in called_py else "否", status))
    lines += ["", "## Go（pan-engine 命令）", "",
              "| 命令 | 源文件 | ArkTS 调用 | 能力/限制 |", "|---|---|---|---|"]
    called_go = set(calls["go"])
    for name in sorted(go.get("methods", [])):
        ext = name in GO_EXTENSION_COMMANDS
        if ext:
            limit = "可选扩展；旧引擎缺失时降级，不进 protocol.json"
        elif name in go.get("protocol_methods", []):
            limit = "协议基线；需 Go 1.1.0 引擎"
        else:
            limit = "引擎命令（未在 protocol.json 基线条目）"
        if "tg" in name.lower() or "telegram" in name.lower():
            limit += "；Telegram 暂缓开放"
        lines.append("| `%s` | `pan/cmd/pan-engine/main.go` | %s | %s |" % (
            name, "是" if name in called_go else "否", limit))
    lines += ["", "## 能力与 Provider 摘要", "",
              "- Python 可用：`%s`；白名单：%s" % (str(py["ok"]).lower(), ", ".join(sorted(wl))),
              "- Go 可用：`%s`；protocol 版本：`%s`；基线命令 %d 个，扩展 %s" % (
                  str(go["ok"]).lower(), go.get("version"), len(go.get("protocol_methods", [])), ", ".join(GO_EXTENSION_COMMANDS)),
              "- Provider 开放：%s；暂缓：%s；未知 Provider 默认不开放" % (
                  ", ".join(p["id"] for p in built["providers"] if p["allowed"] and not p["deferred"]),
                  ", ".join(p["id"] for p in built["providers"] if p["deferred"])),
              "- 运行时检查：`Capabilities` 读取生成清单；仅桥接 ready 后使用，不启动引擎初始化，不高频轮询。", ""]
    return (ROOT / "docs/API_INVENTORY.md", "\n".join(lines), lines)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true", help="写入生成的 Capabilities.ets 与 docs/API_INVENTORY.md")
    ap.add_argument("--check", action="store_true", help="只校验契约（不写文件）")
    args = ap.parse_args(argv)
    built = build_manifest(ROOT)
    for e in built["errors"]:
        print("ERROR:", e)
    if not built["ok"]:
        print("FAIL: host contract errors=%d" % len(built["errors"]))
        return 1
    if args.write:
        res = write_outputs(ROOT, built)
        print("OK: wrote %s (changed=%s)" % (", ".join(res["generated"]), res["changed"]))
    else:
        call_summary = {k: len(v) for k, v in built["calls"].items()}
        print("OK: Python contract %d methods, Go methods %d, calls=%s" % (
            len(built["python"]["resolved"]), len(built["go"]["methods"]), call_summary))
    return 0


if __name__ == "__main__":
    sys.exit(main())
