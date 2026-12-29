"""HarmonyOS JSON gateway over the original Android bridge (pure Python).

NAPI `invoke(method, argsJSON)` calls `invoke()` on this module; workers push
events that the ArkUI page collects with `poll`.
"""
import base64
import inspect
import json
import os
import queue
import re
import threading
import time
import traceback
import weakref

EVENTS = queue.Queue()
RPC_JOBS = queue.Queue()
RPC_RESULTS = {}
RPC_LOCK = threading.Lock()
RPC_SEQ = 0
RPC_WORKER_STARTED = False
STATE = {
    'ready': False, 'busy': False, 'cancel': False, 'ab': None,
    'files_dir': '', 'cache_dir': '', 'downloads': '', 'keys': [],
    'pins': {},
    'cancel_mode': '', 'parse_busy': False, 'download_busy': False,
    'connections': 8, 'speed_limit_kb': 0, 'apply_connections': None,
    'comments_cancel': False, 'comments_progress': {},
    'proxy': '',
}
SPEED_PATCHED = False
# 鸿蒙侧合法业务调用的显式白名单：NAPI 不可用任意名字反射上游内部方法。
BRIDGE_CALL_WHITELIST = frozenset({
    # 原版只读/生命周期与站点、合集、历史记录接口（全部直接转发 android_bridge 导出函数）
    'direct_media_url', 'retain_result', 'release_result', 'extract_urls', 'unwrap_links',
    'no_link_reason', 'video_resume_token', 'pixiv_verify_private', 'collection_entries',
    'collection_more', 'collection_switch', 'cover', 'danmaku_prepare', 'gallery_name',
    'history_add', 'history_clear', 'history_delete', 'history_delete_selected',
    'history_details', 'history_item', 'history_list', 'history_move', 'history_outputs',
    'history_rename', 'history_sections', 'history_targets', 'parse_add', 'parse_clear',
    'parse_counts', 'parse_delete', 'parse_list', 'parse_move', 'parse_rename',
    'parsed_details', 'section_create', 'section_delete', 'section_hidden', 'section_update',
    'set_codec_pref', 'set_connections', 'set_show_hdr', 'help_json', 'core_info', 'core_reset',
})
RPC_CALL_WHITELIST = frozenset({
    'qr_poll', 'bili_status', 'qr_start', 'bili_logout',
    'bili_favorites', 'site_cookies_save', 'cookies_status', 'cookies_clear',
    'logins_check', 'login_test', 'cookies_preview', 'cookies_accept', 'cookies_import',
    'save_bilibili_cookies', 'core_info', 'core_latest', 'core_reset', 'app_check',
    'comments_fetch', 'comments_status', 'comments_cancel', 'danmaku_prepare',
})
INTERNAL_RPC_NAMES = frozenset({'comments_status', 'comments_cancel'})

# 协议层参数允许列表与类型：只有这里声明过的执行参数才能进入上游实现。
PARSE_ARGS = {
    'url': ('str', 65536, True), 'playlet': ('str', 16384, False),
    'private_pick': ('str', 256, False), 'probe': ('bool', 0, False),
    'note': ('str', 2048, False), 'request_id': ('str', 128, False),
}
DOWNLOAD_ARGS = {
    'key': ('str', 512, False), 'index': ('int', 0, False), 'choice': ('str', 512, False),
    'want_subs': ('bool', 0, False), 'out_dir': ('str', 2048, False),
    'task_id': ('str', 128, False), 'tag': ('str', 512, False), 'pick': ('str', 512, False),
    'reparse_url': ('str', 65536, False), 'playlet': ('str', 16384, False),
    'private_pick': ('str', 256, False),
    'video_key': ('str', 1024, False), 'title': ('str', 4096, False),
    'platform': ('str', 256, False), 'uploader': ('str', 1024, False),
    'duration': ('number', 0, False),
}
RESUME_ARGS = {
    'token': ('str', 16384, True), 'out_dir': ('str', 2048, False),
    'task_id': ('str', 128, False), 'want_subs': ('bool', 0, False),
    'pick': ('str', 512, False), 'choice': ('str', 512, False),
    'index': ('int', 0, False),
}
CLIP_PREPARE_ARGS = {
    'key': ('str', 512, True), 'index': ('str_or_int', 512, False),
    'start': ('number', 0, True), 'end': ('number', 0, True),
    'out_dir': ('str', 2048, True), 'task_id': ('str', 128, False),
    'request_id': ('str', 128, False),
}
RESUME_TOKEN_ARGS = {'key': ('str', 512, True), 'choice': ('str', 512, False)}
CLIP_READ_ARGS = {'id': ('int', 0, True), 'start': ('int', 0, True), 'end': ('int', 0, True)}
# 每个后台 RPC 接口只接受其契约参数；未知字段直接拒绝，不向下游透传。
RPC_ARG_SCHEMAS = {
    'qr_start': {'out_png': ('str', 2048, False)},
    'qr_poll': {}, 'bili_status': {}, 'bili_logout': {}, 'bili_favorites': {},
    'site_cookies_save': {'site': ('str', 256, True), 'cookies_json': ('str', 1048576, True)},
    'cookies_status': {}, 'cookies_clear': {'site': ('str', 256, False)},
    'logins_check': {'force': ('bool', 0, False)},
    'login_test': {'site': ('str', 256, True)},
    'cookies_preview': {'text': ('str', 2097152, True)},
    'cookies_accept': {'text': ('str', 2097152, True), 'selected': ('str_list', 256, False)},
    'cookies_import': {'src_path': ('str', 2048, True)},
    'save_bilibili_cookies': {'cookie_header': ('str', 65536, True)},
    'core_info': {}, 'core_latest': {'channel': ('str', 32, False)},
    'core_reset': {}, 'app_check': {'current': ('str', 128, True)},
    'comments_fetch': {'url': ('str', 65536, True), 'opts_json': ('str', 65536, False),
                       'out_root': ('str', 2048, True), 'yt_key': ('str', 512, False)},
    'comments_status': {}, 'comments_cancel': {},
    'danmaku_prepare': {'key': ('str', 512, True), 'index': ('str_or_int', 0, False),
                        'out_dir': ('str', 2048, True), 'start': ('number', 0, False),
                        'end': ('number', 0, False), 'area': ('int', 0, False)},
}


def _coerce_arg(name, value, spec):
    kind, maxlen, required = spec
    if value is None:
        if required:
            raise ValueError('缺少参数: ' + name)
        return None
    if kind == 'str':
        if not isinstance(value, str):
            raise ValueError('参数类型错误: ' + name + ' 需要字符串')
        if len(value) > maxlen:
            raise ValueError('参数过长: ' + name)
        return value
    if kind == 'bool':
        if not isinstance(value, bool):
            raise ValueError('参数类型错误: ' + name + ' 需要布尔值')
        return value
    if kind == 'int':
        if isinstance(value, bool) or not isinstance(value, int):
            raise ValueError('参数类型错误: ' + name + ' 需要整数')
        return value
    if kind == 'number':
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            raise ValueError('参数类型错误: ' + name + ' 需要数值')
        if value != value or value in (float('inf'), float('-inf')):
            raise ValueError('参数类型错误: ' + name + ' 需要有限数值')
        return value
    if kind == 'str_or_int':
        if isinstance(value, bool) or not isinstance(value, (str, int)):
            raise ValueError('参数类型错误: ' + name + ' 需要字符串或整数')
        if isinstance(value, str) and len(value) > maxlen:
            raise ValueError('参数过长: ' + name)
        return value
    if kind == 'str_list':
        if not isinstance(value, list) or any(not isinstance(v, str) or len(v) > maxlen for v in value):
            raise ValueError('参数类型错误: ' + name + ' 需要字符串数组')
        return list(value)
    raise ValueError('不支持的参数类型: ' + name)


def _validate_args(payload, schema, label):
    if not isinstance(payload, dict):
        raise ValueError(label + ' 参数必须是对象')
    extra = [k for k in payload if k not in schema]
    if extra:
        raise ValueError(label + ' 包含未授权参数: ' + ','.join(sorted(str(k) for k in extra)[:5]))
    out = {}
    for key, spec in schema.items():
        if key in payload:
            out[key] = _coerce_arg(key, payload[key], spec)
        elif spec[2]:
            raise ValueError('缺少参数: ' + key)
    return out


class _CommentsJobState:
    def __init__(self):
        self.cancelled = False
        self.progress = {}


class _CommentsCallback:
    def __init__(self, job_state):
        self._state = job_state

    def is_cancelled(self):
        return bool(self._state.cancelled)

    def on_progress(self, raw):
        try:
            self._state.progress = json.loads(raw)
        except Exception:
            self._state.progress = {'message': str(raw)[:200]}


def _run_comments_job(job):
    job_id = job['id']
    job_state = job['state']
    try:
        ab = STATE['ab']
        values = dict(job.get('args') or {})
        values['callback'] = _CommentsCallback(job_state)
        result = ab.comments_fetch(**values)
        result = json.loads(json.dumps(result, ensure_ascii=False))
        entry = {'ok': True, 'state': 'done', 'result': result, 'error': ''}
    except Exception as e:
        _log('rpc comments_fetch error: ' + traceback.format_exc())
        entry = {'ok': False, 'state': 'error', 'result': None, 'error': _error(e)}
    finally:
        with RPC_LOCK:
            if STATE.get('comments_job') is job_state:
                STATE['comments_job'] = None
                STATE['comments_progress'] = {}
    with RPC_LOCK:
        RPC_RESULTS[job_id] = entry
MAX_KEYS = 64
KEYS_LOCK = threading.Lock()


def emit(**event):
    EVENTS.put(event)


def _drain():
    while True:
        try:
            EVENTS.get_nowait()
        except queue.Empty:
            return


def _reply(obj):
    return json.dumps(obj, ensure_ascii=False)


def _error(e):
    return (str(e).strip() or e.__class__.__name__)[:900]


def _log(text):
    try:
        root = STATE['files_dir'] or os.environ.get('TMPDIR') or '.'
        os.makedirs(root, exist_ok=True)
        with open(os.path.join(root, 'bridge.log'), 'a', encoding='utf-8') as f:
            f.write(time.strftime('%Y-%m-%d %H:%M:%S ') + str(text) + '\n')
    except Exception:
        pass


def _rpc_worker():
    """Run bridge network calls off the ArkUI/NAPI thread, in submit order.

    A single daemon worker keeps Bilibili QR start/poll/logout ordered.  Each
    upstream request has its own timeout, so a dead network fails the job
    instead of holding the UI thread.  Results are bounded by id and collected
    explicitly with rpc_take.
    """
    while True:
        job = RPC_JOBS.get()
        job_id = job['id']
        try:
            ab = STATE['ab']
            if ab is None:
                raise RuntimeError('内核尚未初始化')
            if job['name'] not in RPC_CALL_WHITELIST:
                raise PermissionError('接口未授权: ' + str(job['name']))
            if job['name'] == 'comments_fetch':
                threading.Thread(target=_run_comments_job, args=(job,), daemon=True).start()
                continue
            if job['name'] == 'comments_status':
                job_state = STATE.get('comments_job')
                result = {'progress': (job_state.progress if job_state else STATE.get('comments_progress') or {}),
                          'cancel_requested': bool(job_state and job_state.cancelled)}
                entry = {'ok': True, 'state': 'done', 'result': result, 'error': ''}
                with RPC_LOCK:
                    RPC_RESULTS[job_id] = entry
                continue
            if job['name'] == 'comments_cancel':
                job_state = STATE.get('comments_job')
                if job_state is not None:
                    job_state.cancelled = True
                STATE['comments_cancel'] = True
                entry = {'ok': True, 'state': 'done', 'result': {'ok': True}, 'error': ''}
                with RPC_LOCK:
                    RPC_RESULTS[job_id] = entry
                continue
            fn = getattr(ab, job['name'], None)
            if not callable(fn):
                raise RuntimeError('未知接口: ' + str(job['name']))
            values = job.get('args')
            result = fn(**values) if isinstance(values, dict) else fn(*values)
            result = json.loads(json.dumps(result, ensure_ascii=False))
            entry = {'ok': True, 'state': 'done', 'result': result, 'error': ''}
        except Exception as e:
            _log('rpc ' + str(job.get('name')) + ' error: ' + traceback.format_exc())
            entry = {'ok': False, 'state': 'error', 'result': None, 'error': _error(e)}
        with RPC_LOCK:
            RPC_RESULTS[job_id] = entry
            while len(RPC_RESULTS) > 64:
                RPC_RESULTS.pop(next(iter(RPC_RESULTS)))


def _rpc_submit(payload):
    global RPC_SEQ, RPC_WORKER_STARTED
    if not isinstance(payload, dict):
        return {'ok': False, 'id': '', 'error': 'RPC 参数必须是对象'}
    name = str(payload.get('name') or '')
    if name not in RPC_CALL_WHITELIST:
        return {'ok': False, 'id': '', 'error': '接口未授权'}
    ab = STATE['ab']
    if ab is None:
        return {'ok': False, 'id': '', 'error': '内核尚未初始化'}
    raw_values = payload.get('args')
    if raw_values is None:
        raw_values = {}
    fn = getattr(ab, name, None)
    try:
        if name in RPC_ARG_SCHEMAS:
            values = _validate_args(raw_values, RPC_ARG_SCHEMAS[name], name)
        else:
            if not isinstance(raw_values, dict):
                raise ValueError('RPC 参数必须是对象')
            if not callable(fn):
                raise ValueError('未知接口')
            inspect.signature(fn).bind(**raw_values)
            values = raw_values
    except (ValueError, TypeError) as e:
        return {'ok': False, 'id': '', 'error': _error(e)}
    if name not in INTERNAL_RPC_NAMES and not callable(fn):
        return {'ok': False, 'id': '', 'error': '未知接口'}
    job_state = None
    if name == 'comments_fetch':
        with RPC_LOCK:
            if STATE.get('comments_job') is not None:
                return {'ok': False, 'id': '', 'error': '已有评论抓取进行中'}
            job_state = _CommentsJobState()
            STATE['comments_job'] = job_state
            STATE['comments_cancel'] = False
            STATE['comments_progress'] = {}
    with RPC_LOCK:
        RPC_SEQ += 1
        job_id = 'rpc-' + str(RPC_SEQ)
        RPC_RESULTS[job_id] = {'ok': True, 'state': 'pending', 'result': None, 'error': ''}
        if not RPC_WORKER_STARTED:
            RPC_WORKER_STARTED = True
            threading.Thread(target=_rpc_worker, daemon=True).start()
    RPC_JOBS.put({'id': job_id, 'name': name, 'args': values, 'state': job_state})
    return {'ok': True, 'id': job_id, 'error': ''}


def _rpc_take(payload):
    job_id = str(payload.get('id') or '')
    with RPC_LOCK:
        entry = RPC_RESULTS.get(job_id)
    if entry is None:
        return {'ok': False, 'id': job_id, 'state': 'missing', 'result': None, 'error': '请求已过期'}
    return {'ok': entry['ok'], 'id': job_id, 'state': entry['state'],
            'result': entry['result'], 'error': entry['error']}


# 与上游 app/pan.py 的磁力链接提取规则保持一致（pan.py 依赖 Qt，无法直接导入）。
# 普通 URL、BV 号、平衡括号与尾部标点处理全部复用上游 app/core/links.py。
_MAGNET_RE = re.compile(r'magnet:\?[^\s"\'<>，。；！？、（）【】《》「」]+', re.I)
_UPSTREAM_LINKS = None


def _upstream_links():
    global _UPSTREAM_LINKS
    if _UPSTREAM_LINKS is not None:
        return _UPSTREAM_LINKS
    try:
        from app.core.links import extract_urls, unwrap_links, no_link_reason
    except Exception:
        # 离线单元测试不启动完整 app 包，直接加载上游纯 Python 模块。
        import importlib.util
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        path = os.path.join(root, 'app', 'core', 'links.py')
        spec = importlib.util.spec_from_file_location('linkdown_upstream_links', path)
        if spec is None or spec.loader is None:
            raise RuntimeError('链接提取模块不可用')
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        extract_urls, unwrap_links, no_link_reason = mod.extract_urls, mod.unwrap_links, mod.no_link_reason
    _UPSTREAM_LINKS = (extract_urls, unwrap_links, no_link_reason)
    return _UPSTREAM_LINKS


def extract_links_from_text(text):
    """统一从普通文本/分享文案中提取可解析链接，保持原始顺序并精确去重。"""
    raw = str(text or '')
    if not raw.strip():
        return {'ok': False, 'urls': [], 'error': '请先粘贴链接或分享文本'}
    extract_urls, unwrap_links, no_link_reason = _upstream_links()
    normalized = unwrap_links(raw)
    magnets = [m.group(0).rstrip('.,;:!?)]}>') for m in _MAGNET_RE.finditer(normalized)]
    without = _MAGNET_RE.sub(' ', normalized)
    ordinary = list(extract_urls(without))
    candidates = magnets + ordinary
    limit = len(normalized) + 1

    def position(u):
        pos = normalized.find(u)
        if pos >= 0:
            return pos
        # 上游会把裸 BV 号补成完整链接，按原始 BV 号的位置排序。
        m = re.search(r'BV[0-9A-Za-z]{10}', u)
        if m:
            p = normalized.find(m.group(0))
            if p >= 0:
                return p
        return limit

    ordered = []
    seen = set()
    for u in sorted(candidates, key=position):
        if u and u not in seen:
            seen.add(u)
            ordered.append(u)
    if not ordered:
        reason = no_link_reason(raw)
        return {'ok': False, 'urls': [], 'error': reason or '没有识别到有效链接，请粘贴视频、网盘或分享链接'}
    return {'ok': True, 'urls': ordered, 'error': ''}


class _MediaCaps:
    """Phone-like capability answer; over-allowing is safe because the UI can
    still choose any listed stream and merging can reject unsupported codecs."""
    def container_for(self, family, width, height, fps, hdr=False):
        if family == 'vp9':
            return 'webm'
        if family in ('h264', 'h265', 'av1'):
            return 'mp4'
        return ''


class _Callback:
    def __init__(self, task_id=''):
        self.task_id = task_id

    def is_cancelled(self):
        return bool(STATE['cancel'])

    def on_progress(self, done, total, speed, stage):
        emit(event='progress', task_id=self.task_id, done=int(done or 0), total=int(total or 0),
             speed=int(speed or 0), stage=str(stage or ''))

    def on_retry(self, text):
        emit(event='progress', task_id=self.task_id, done=0, total=0, speed=0, stage=str(text or ''))


class _ResumeCallback(_Callback):
    """记录首次进度值，作为是否真的复用了已有字节的证据（不凭尝试过就宣称续传成功）。"""
    def __init__(self, task_id=''):
        super().__init__(task_id)
        self.first_done = None
        self.saw_progress = False

    def on_progress(self, done, total, speed, stage):
        self.saw_progress = True
        if self.first_done is None:
            self.first_done = int(done or 0)
        super().on_progress(done, total, speed, stage)


def _collect_keys(obj):
    keys = []

    def walk(o):
        if isinstance(o, dict):
            for k, v in o.items():
                if k == 'key' and isinstance(v, str) and v.startswith('parse:'):
                    if v not in keys:
                        keys.append(v)
                else:
                    walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)

    walk(obj)
    return keys


def _trim_unpinned_locked():
    """Bound only unpinned parse keys. Keys pinned by queued/paused/active tasks
    stay alive until their task releases them, so a long parse stream can never
    evict a key a task still needs."""
    ab = STATE['ab']
    pinned = set(STATE['pins'].values())
    unpinned = [k for k in STATE['keys'] if k not in pinned]
    excess = len(unpinned) - MAX_KEYS
    if excess <= 0:
        return
    for old in unpinned[:excess]:
        try:
            STATE['keys'].remove(old)
        except ValueError:
            pass
        try:
            ab.release_result(old)
        except Exception:
            pass


def _pin_task_key_locked(task_id, key):
    if not task_id or not key or key not in STATE['keys']:
        return False
    old = STATE['pins'].get(task_id)
    if old == key:
        return True
    STATE['pins'][task_id] = key
    if old and old != key:
        _trim_unpinned_locked()
    return True


def _unpin_task_key_locked(task_id):
    STATE['pins'].pop(task_id, None)
    _trim_unpinned_locked()


def _remember_keys(data):
    """Retain parsed results across parse calls so queued/repeated downloads
    can still use their original keys. Unpinned keys are bounded to MAX_KEYS;
    pinned keys are released only when the owning task unpins them."""
    with KEYS_LOCK:
        for key in _collect_keys(data):
            if key not in STATE['keys']:
                STATE['keys'].append(key)
        _trim_unpinned_locked()


def _install_speed_limit_patch(ab):
    """Route limited downloads through yt-dlp/fastfd so the cap is enforced.

    The fast multi-connection downloader ignores yt-dlp's ``ratelimit``.  The
    wrappers below are intentionally installed only in this HarmonyOS gateway;
    upstream ``app`` / ``android_bridge`` sources stay untouched.  A limit is
    read when each stream/download starts (changing it does not retune an
    already running yt-dlp downloader).
    """
    global SPEED_PATCHED
    if SPEED_PATCHED:
        return True
    try:
        import importlib
        bd = importlib.import_module('bridge_download')
        core = importlib.import_module('app.core')
        core_options = importlib.import_module('app.core.options')
        orig_direct = bd._is_direct
        orig_base = core_options.base_options
        orig_set_connections = ab.set_connections
        if not callable(orig_direct) or not callable(orig_base) or not callable(orig_set_connections):
            raise RuntimeError('限速挂载点不可用')
    except Exception:
        _log('speed limit patch unavailable: ' + traceback.format_exc())
        return False

    # 活跃下载器集合：改限速时直接写入正在用的 params，yt-dlp 的 slow_down 每次都会读它，
    # 因此不必等当前任务结束（也支持从「不限速」中途开启限速）。
    active = weakref.WeakSet()
    STATE['active_downloaders'] = active
    from yt_dlp.downloader.common import FileDownloader
    orig_slow_down = FileDownloader.slow_down

    def tracked_slow_down(self, start_time, now, byte_counter):
        active.add(self)
        limit = int(STATE.get('speed_limit_kb') or 0)
        self.params['ratelimit'] = limit * 1024 if limit > 0 else None
        return orig_slow_down(self, start_time, now, byte_counter)

    FileDownloader.slow_down = tracked_slow_down

    def limited_direct(f):
        if int(STATE.get('speed_limit_kb') or 0) > 0:
            return False
        return orig_direct(f)

    def limited_base_options(settings, logger):
        opts = orig_base(settings, logger)
        limit = int(STATE.get('speed_limit_kb') or 0)
        if limit > 0 and isinstance(opts, dict):
            opts['ratelimit'] = limit * 1024
        return opts

    def tracked_set_connections(n):
        try:
            preferred = int(n)
        except Exception:
            preferred = 8
        preferred = max(1, min(32, preferred))
        STATE['connections'] = preferred
        effective = 1 if int(STATE.get('speed_limit_kb') or 0) > 0 else preferred
        return orig_set_connections(effective)

    def apply_connections():
        preferred = int(STATE.get('connections') or 8)
        effective = 1 if int(STATE.get('speed_limit_kb') or 0) > 0 else preferred
        try:
            orig_set_connections(effective)
        except Exception:
            _log('speed limit apply connections error: ' + traceback.format_exc())

    bd._is_direct = limited_direct
    core_options.base_options = limited_base_options
    core.base_options = limited_base_options
    ab.set_connections = tracked_set_connections
    STATE['apply_connections'] = apply_connections
    SPEED_PATCHED = True
    return True


def _install_ohos_media_patch():
    """让原版把音频转码/提取交给正式 HAP 进程内的 FFmpeg（libffmpegwrap.so）。

    原版在 yt-dlp 下载后用 ffmpeg 可执行文件提取音轨、转 MP3/FLAC。鸿蒙应用沙箱不能
    exec 外部可执行文件，因此这里只移除 yt-dlp 的 FFmpegExtractAudio 后处理器，
    保留原版下载与选流逻辑；下载完成后由 ArkTS 调用进程内封装完成转换。
    """
    try:
        from app.core import manager as mgr
        orig_build_opts = mgr.DownloadManager._build_opts

        def build_opts(self, task, logger):
            opts = orig_build_opts(self, task, logger)
            try:
                conv = getattr(task.option, 'convert', '')
                if conv in ('m4a', 'mp3', 'flac'):
                    opts['postprocessors'] = [p for p in (opts.get('postprocessors') or [])
                                              if not (isinstance(p, dict) and p.get('key') == 'FFmpegExtractAudio')]
                    opts.pop('final_ext', None)
            except Exception:
                _log('ohos media opts patch: ' + traceback.format_exc())
            return opts

        mgr.DownloadManager._build_opts = build_opts
        # m4a：原版提取音轨后只保留 .m4a。这里原样返回源文件，由 HAP 内的
        # libffmpegwrap.so 做无损 AAC stream copy 后再发布 .m4a。
        mgr.DownloadManager._extract_audio = lambda self, task, source: source
        # 鸿蒙版具备进程内 FFmpeg：放开原版桌面端已有的 MP3 音频转换选项。
        # 手机端 _usable 默认只放行 m4a/gif，这里在解析结果上追加原版 quality
        # 生成的 MP3 选项，由封装层转码（不调用外部 ffmpeg 可执行文件）。
        import android_bridge as ab
        from app.core import quality as _quality
        orig_phone_options = ab._phone_options

        def phone_options(info):
            info, opts = orig_phone_options(info)
            if not any(getattr(o, 'convert', '') == 'mp3' for o in opts):
                try:
                    extra = _quality.build_options(info, ab._codec_pref, hdr=ab._show_hdr)
                    for o in extra:
                        if getattr(o, 'convert', '') == 'mp3':
                            opts.append(o)
                            break
                except Exception:
                    _log('ohos mp3 option: ' + traceback.format_exc())
            return info, opts

        ab._phone_options = phone_options
        _log('ohos media patch installed')
    except Exception:
        _log('ohos media patch unavailable: ' + traceback.format_exc())


def _set_speed_limit(payload):
    try:
        kb = int(payload.get('speed_limit_kb') or 0)
    except Exception:
        kb = 0
    kb = max(0, min(kb, 1024 * 1024))
    STATE['speed_limit_kb'] = kb
    active = STATE.get('active_downloaders')
    if active is not None:
        for downloader in list(active):
            try:
                downloader.params['ratelimit'] = kb * 1024 if kb > 0 else None
            except Exception:
                pass
    # 多连接直链加速下载（app/fastdl.py）不经过 yt-dlp 的 slow_down：给它同一个限速值，
    # 正在运行的 FastDownloader 也会在下一次读取时立即被节流；解除限速后恢复原读取块。
    try:
        import app.fastdl as _fastdl
        _fastdl.set_rate_limit(kb * 1024 if kb > 0 else 0)
    except Exception:
        _log('fastdl rate apply error: ' + traceback.format_exc())
    fn = STATE.get('apply_connections')
    if callable(fn):
        fn()
    return {
        'ok': True,
        'speed_limit_kb': kb,
        'connections': int(STATE.get('connections') or 8),
        'patched': bool(SPEED_PATCHED),
    }


def _install_proxy_patch(ab):
    try:
        if getattr(ab, '_ohos_orig_settings', None) is None:
            orig = ab._settings
            ab._ohos_orig_settings = orig
            def _settings_with_proxy():
                settings = orig()
                try:
                    settings.proxy = str(STATE.get('proxy') or '')
                except Exception:
                    pass
                return settings
            ab._settings = _settings_with_proxy
    except Exception:
        _log('proxy patch error: ' + traceback.format_exc())


def _do_init(payload):
    if STATE['ready']:
        return {'ok': True}
    import android_bridge as ab
    files = payload.get('files_dir') or os.path.join(os.path.dirname(os.path.dirname(
        os.path.dirname(os.path.abspath(__file__)))), 'files')
    cache = payload.get('cache_dir') or os.path.join(files, 'cache')
    os.makedirs(files, exist_ok=True)
    os.makedirs(cache, exist_ok=True)
    ab.init(files, cache)
    _install_proxy_patch(ab)
    ab.set_media_caps(_MediaCaps())
    try:
        preferred_connections = max(1, min(32, int(payload.get('connections') or 8)))
    except Exception:
        preferred_connections = 8
    ab.set_connections(preferred_connections)
    ab.set_codec_pref(str(payload.get('codec_pref') or 'compat'))
    ab.set_show_hdr(bool(payload.get('show_hdr', True)))
    STATE.update(ready=True, ab=ab, files_dir=files, cache_dir=cache,
                 downloads=os.path.join(files, 'downloads'),
                 connections=preferred_connections, speed_limit_kb=0)
    os.makedirs(STATE['downloads'], exist_ok=True)
    _install_speed_limit_patch(ab)
    _install_ohos_media_patch()
    _set_speed_limit({'speed_limit_kb': payload.get('speed_limit_kb', 0)})
    _log('initialized core; yt-dlp=' + str(getattr(getattr(__import__('app'), 'branding', None), 'VERSION', '')))
    return {'ok': True}


def _parse_worker(payload):
    url = str(payload.get('url') or '')
    request_id = str(payload.get('request_id') or '')
    try:
        extracted = extract_links_from_text(url)
        if not extracted['ok']:
            raise ValueError(extracted['error'])
        url = extracted['urls'][0]
        payload['url'] = url
        ab = STATE['ab']
        raw = ab.parse(url=url, probe=bool(payload.get('probe', True)),
                       note=payload.get('note'),
                       playlet=str(payload.get('playlet') or ''),
                       private_pick=str(payload.get('private_pick') or ''))
        data = json.loads(raw)
        _remember_keys(data)
        _log('parse ok keys=' + ','.join(_collect_keys(data)) + ' request=' + request_id)
        emit(event='parsed', data=data, request_id=request_id, url=url)
    except Exception as e:
        _log('parse error request=' + request_id + ': ' + traceback.format_exc())
        emit(event='error', phase='parse', request_id=request_id, url=url, message=_error(e))
    finally:
        STATE['parse_busy'] = False
        STATE['busy'] = bool(STATE['download_busy'])


class _Reselect(Exception):
    """原视频/原档位无法唯一确认：保留进度并要求用户重新选择，绝不静默换。"""
    def __init__(self, reason, message):
        super().__init__(message)
        self.reason = reason


def _match_restart_video(reparsed, payload):
    videos = reparsed.get('videos')
    if str(reparsed.get('key') or '').startswith('parse:'):
        candidates = [reparsed]
    elif isinstance(videos, list) and videos:
        candidates = [v for v in videos if isinstance(v, dict)]
    else:
        candidates = [reparsed]
    candidates = [v for v in candidates if isinstance(v, dict)]
    expected_vk = str(payload.get('video_key') or '')
    title = str(payload.get('title') or '')
    platform = str(payload.get('platform') or '')
    uploader = str(payload.get('uploader') or '')
    duration = payload.get('duration')
    if expected_vk:
        matched = [v for v in candidates if str(v.get('video_key') or '') == expected_vk]
        if len(matched) == 1:
            return matched[0]
        if len(matched) > 1:
            raise _Reselect('video_ambiguous', '解析结果里有多个相同的视频，无法确认原视频。已保留进度，请重新解析后选择。')
        raise _Reselect('video_missing', '原来的视频已不在这个链接的解析结果里。已保留进度，请重新解析后选择。')
    if title or platform or uploader or duration not in (None, '', 0):
        def same(v):
            if title and str(v.get('title') or '') != title:
                return False
            if platform and str(v.get('platform') or '') != platform:
                return False
            if uploader and str(v.get('uploader') or '') != uploader:
                return False
            if duration not in (None, '', 0):
                try:
                    if abs(float(v.get('duration') or 0) - float(duration)) > 0.5:
                        return False
                except (TypeError, ValueError):
                    return False
            return True
        matched = [v for v in candidates if same(v)]
        if len(matched) == 1:
            return matched[0]
        if len(matched) > 1:
            raise _Reselect('video_ambiguous', '解析结果里有多个相同标题的视频，无法确认原视频。已保留进度，请重新解析后选择。')
        raise _Reselect('video_missing', '原来的视频已不在这个链接的解析结果里。已保留进度，请重新解析后选择。')
    if len(candidates) == 1:
        return candidates[0]
    raise _Reselect('video_ambiguous', '原任务没有保存视频标识，且链接解析出多个视频。已保留进度，请重新解析后选择。')


def _option_signature(opt):
    """原版选项签名：上游 parse_results._choice 的规范 JSON 字符串。"""
    if isinstance(opt, dict):
        return str(opt.get('choice') or '')
    return ''


def _pick_restart_index(video, payload):
    options = video.get('options') or []
    if not isinstance(options, list) or not options:
        raise _Reselect('option_missing', '重新解析后没有可选画质或格式。已保留进度，请重新解析后选择。')
    choice = str(payload.get('choice') or '')
    if choice:
        matches = [i for i, o in enumerate(options) if _option_signature(o) == choice]
        if len(matches) == 1:
            return matches[0]
        if len(matches) > 1:
            raise _Reselect('option_ambiguous', '原画质/格式在新列表里出现多个相同签名，无法确认。已保留进度，请重新选择。')
        raise _Reselect('option_changed', '原来的画质或格式已不可用（档位发生变化）。已保留进度，请重新选择。')
    tag = str(payload.get('tag') or '')
    if tag:
        matches = [i for i, o in enumerate(options) if isinstance(o, dict) and str(o.get('tag') or '') == tag]
        if len(matches) == 1:
            return matches[0]
        if len(matches) > 1:
            signatures = {_option_signature(options[i]) for i in matches}
            if len(signatures) == 1:
                return matches[0]
            raise _Reselect('option_ambiguous', '原任务的标记对应多个不同画质/格式，无法确认。已保留进度，请重新选择。')
        raise _Reselect('option_changed', '原来的标记已不可用（档位发生变化）。已保留进度，请重新选择。')
    if len(options) == 1:
        return 0
    raise _Reselect('option_ambiguous', '原任务没有保存格式签名且存在多个画质/格式。已保留进度，请重新选择。')


def _dir_snapshot(root):
    snap = {}
    try:
        for dirpath, _, files in os.walk(root):
            for name in files:
                p = os.path.join(dirpath, name)
                try:
                    st = os.stat(p, follow_symlinks=False)
                    if os.path.isfile(p) and not os.path.islink(p):
                        snap[os.path.relpath(p, root)] = (st.st_size, st.st_mtime_ns)
                except OSError:
                    pass
    except OSError:
        pass
    return snap


def _download_evidence(before, out_dir, result, cb):
    """只有真实证据才认定复用；没有证据时返回 unknown。"""
    payload_before = {k: v for k, v in before.items() if not os.path.basename(k).startswith('.')}
    if not payload_before:
        return 'new_directory'
    files = result.get('files') if isinstance(result, dict) else None
    if not isinstance(files, list):
        files = []
    reused_existing = False
    touched = False
    for f in files:
        if not isinstance(f, str):
            continue
        try:
            rel = os.path.relpath(f, out_dir)
        except ValueError:
            continue
        if rel.startswith('..'):
            continue
        try:
            st = os.stat(f, follow_symlinks=False)
            now = (st.st_size, st.st_mtime_ns)
        except OSError:
            continue
        if rel in before:
            if before[rel] == now and st.st_size > 0:
                reused_existing = True
            else:
                touched = True
        else:
            touched = True
    if cb.first_done is not None and cb.first_done > 0:
        return 'resumed_bytes'
    if reused_existing and not touched:
        return 'resumed_existing'
    return 'redownloaded' if touched else 'unknown'


def _download_worker(payload):
    task_id = str(payload.get('task_id') or '')
    try:
        ab = STATE['ab']
        key = str(payload.get('key') or '')
        reparsed = False
        if payload.get('reparse_url'):
            reparsed = True
            emit(event='progress', task_id=task_id, done=0, total=0, speed=0, stage='重新解析原链接…')
            extracted = extract_links_from_text(str(payload['reparse_url']))
            if not extracted['ok']:
                raise RuntimeError(extracted['error'])
            reparsed = json.loads(ab.parse(url=extracted['urls'][0], probe=True,
                                            note=None, playlet=str(payload.get('playlet') or ''),
                                            private_pick=str(payload.get('private_pick') or '')))
            _remember_keys(reparsed)
            if reparsed.get('error'):
                raise RuntimeError(str(reparsed['error']))
            try:
                video = _match_restart_video(reparsed, payload)
            except _Reselect as e:
                emit(event='error', phase='download', task_id=task_id, message=str(e),
                     reselect=True, reason=e.reason)
                return
            if not isinstance(video, dict) or not str(video.get('key') or '').startswith('parse:'):
                raise RuntimeError('重新解析未返回可下载视频')
            key = str(video['key'])
            payload['key'] = key
            try:
                picked = _pick_restart_index(video, payload)
            except _Reselect as e:
                emit(event='error', phase='download', task_id=task_id, message=str(e),
                     reselect=True, reason=e.reason)
                return
            payload['index'] = picked
            options = video.get('options') or []
            picked_option = options[picked] if isinstance(options, list) and 0 <= picked < len(options) else {}
            payload['choice'] = str(picked_option.get('choice') or '') if isinstance(picked_option, dict) else ''
            with KEYS_LOCK:
                _pin_task_key_locked(task_id, key)
            emit(event='progress', task_id=task_id, done=0, total=0, speed=0, stage='已核对原链接，准备续传…')
        else:
            with KEYS_LOCK:
                _pin_task_key_locked(task_id, key)
        out_dir = payload.get('out_dir') or os.path.join(
            STATE['downloads'], time.strftime('%Y%m%d-%H%M%S') + '-%03d' % (int(time.time() * 1000) % 1000))
        before = _dir_snapshot(out_dir)
        os.makedirs(out_dir, exist_ok=True)
        index = payload.get('index')
        choice = payload.get('choice')
        choice_arg = choice if isinstance(choice, str) and choice else (
            index if isinstance(index, str) and index else int(index or 0))
        cb = _ResumeCallback(task_id)
        raw = ab.download(key, choice_arg, out_dir,
                          cb, bool(payload.get('want_subs', True)),
                          str(payload.get('pick') or ''))
        data = json.loads(raw)
        data['task_dir'] = out_dir
        data['key'] = key
        data['index'] = int(payload.get('index') or 0) if isinstance(payload.get('index'), int) else (choice_arg if isinstance(choice_arg, int) else 0)
        data['choice'] = str(payload.get('choice') or '') if isinstance(payload.get('choice'), str) else ''
        if data.get('cancelled'):
            data['resumed'] = False
            data['resumeMode'] = 'cancelled'
        elif data.get('error'):
            data['resumed'] = False
            data['resumeMode'] = 'failed'
        else:
            evidence = _download_evidence(before, out_dir, data, cb)
            data['resumed'] = evidence in ('resumed_bytes', 'resumed_existing')
            if reparsed:
                data['resumeMode'] = 'reparse_reused' if data['resumed'] else 'reparse'
            else:
                data['resumeMode'] = evidence
        _log('download finished task=' + task_id + ' fields=' + ','.join(sorted(data.keys())) +
             ' cancelled=' + str(bool(data.get('cancelled'))))
        if data.get('cancelled') and STATE['cancel_mode'] == 'pause':
            emit(event='paused', task_id=task_id, data=data)
        else:
            emit(event='download_done', task_id=task_id, data=data)
    except Exception as e:
        _log('download error task=' + task_id + ': ' + traceback.format_exc())
        emit(event='error', phase='download', task_id=task_id, message=_error(e))
    finally:
        STATE['download_busy'] = False
        STATE['busy'] = bool(STATE['parse_busy'])
        STATE['cancel'] = False
        STATE['cancel_mode'] = ''


def _resume_worker(payload):
    task_id = str(payload.get('task_id') or '')
    try:
        ab = STATE['ab']
        token = str(payload.get('token') or '')
        out_dir = str(payload.get('out_dir') or '') or os.path.join(
            STATE['downloads'], time.strftime('%Y%m%d-%H%M%S') + '-resume')
        os.makedirs(out_dir, exist_ok=True)
        before = _dir_snapshot(out_dir)
        existing = [n for n in before if not n.startswith('.')]
        emit(event='progress', task_id=task_id, done=0, total=0, speed=0, stage='核对原链接与恢复凭据…')
        raw = ab.video_resume(token, out_dir, _Callback(task_id))
        data = json.loads(raw) if isinstance(raw, str) else raw
        if not isinstance(data, dict):
            raise RuntimeError('恢复结果协议不兼容')
        if data.get('cancelled'):
            emit(event='paused', task_id=task_id, data={
                'error': '已取消', 'cancelled': True, 'task_dir': out_dir,
                'key': '', 'choice': str(payload.get('choice') or ''),
                'index': int(payload.get('index') or 0),
                'resumed': False, 'resumeMode': 'cancelled',
            })
            return
        if data.get('error'):
            emit(event='error', phase='resume', task_id=task_id,
                 message=str(data.get('error')), restart=bool(data.get('restart')))
            return
        key = str(data.get('key') or '')
        if not key.startswith('parse:'):
            emit(event='error', phase='resume', task_id=task_id,
                 message='原版恢复接口未返回可用的解析结果，已保留原文件', restart=False)
            return
        if bool(data.get('restart')) and existing:
            emit(event='error', phase='resume', task_id=task_id, restart=True,
                 message='原来的缓存无法安全续用，已保留原文件；请选择重新解析并下载到新目录')
            return
        choice = data.get('choice')
        if isinstance(choice, str) and choice:
            choice_arg = choice
        else:
            emit(event='error', phase='resume', task_id=task_id, restart=False,
                 message='恢复接口没有返回明确的画质或格式。已保留进度，请重新选择。')
            return
        with KEYS_LOCK:
            if key not in STATE['keys']:
                STATE['keys'].append(key)
            _pin_task_key_locked(task_id, key)
        cb = _ResumeCallback(task_id)
        raw = ab.download(key, choice_arg, out_dir, cb,
                          bool(payload.get('want_subs', True)),
                          str(payload.get('pick') or ''))
        result = json.loads(raw)
        result['task_dir'] = out_dir
        result['key'] = key
        result['choice'] = choice_arg if isinstance(choice_arg, str) else str(result.get('choice') or '')
        result['index'] = int(payload.get('index') or 0)
        if result.get('cancelled'):
            result['resumed'] = False
            result['resumeMode'] = 'cancelled'
        elif result.get('error'):
            result['resumed'] = False
            result['resumeMode'] = 'failed'
        else:
            evidence = _download_evidence(before, out_dir, result, cb)
            result['resumed'] = evidence in ('resumed_bytes', 'resumed_existing')
            result['resumeMode'] = evidence
        _log('resume finished task=' + task_id + ' fields=' + ','.join(sorted(result.keys())) +
             ' cancelled=' + str(bool(result.get('cancelled'))))
        if result.get('cancelled') and STATE['cancel_mode'] == 'pause':
            emit(event='paused', task_id=task_id, data=result)
        else:
            emit(event='download_done', task_id=task_id, data=result)
    except Exception as e:
        _log('resume error task=' + task_id + ': ' + traceback.format_exc())
        emit(event='error', phase='resume', task_id=task_id, message=_error(e), restart=False)
    finally:
        STATE['download_busy'] = False
        STATE['busy'] = bool(STATE['parse_busy'])
        STATE['cancel'] = False
        STATE['cancel_mode'] = ''


def _clip_prepare_worker(payload):
    request_id = str(payload.get('request_id') or '')
    try:
        ab = STATE['ab']
        raw = ab.clip_prepare(payload['key'], payload.get('index') if payload.get('index') is not None else 0,
                              float(payload.get('start') or 0), float(payload.get('end') or 0),
                              payload['out_dir'], _Callback(request_id))
        data = json.loads(raw) if isinstance(raw, str) else {'error': '片段接口返回协议不兼容'}
    except Exception as e:
        _log('clip_prepare error: ' + traceback.format_exc())
        data = {'error': _error(e)}
    emit(event='clip_ready', request_id=request_id, data=data)


def _clip_read(payload):
    args = _validate_args(payload, CLIP_READ_ARGS, 'clip_read')
    if args['start'] < 0 or args['end'] < args['start']:
        raise ValueError('片段范围无效')
    if args['end'] - args['start'] > 2 * 1024 * 1024:
        raise ValueError('单次片段读取不能超过 2 MiB')
    ab = STATE['ab']
    raw = ab.clip_read(args['id'], args['start'], args['end'])
    if raw is None:
        raw = b''
    if isinstance(raw, str):
        raw = raw.encode('utf-8')
    if not isinstance(raw, (bytes, bytearray)):
        raise ValueError('片段接口返回类型不兼容')
    data = bytes(raw)
    if len(data) > 2 * 1024 * 1024:
        raise ValueError('片段接口单次返回超过 2 MiB')
    return {'ok': True, 'length': len(data), 'data': base64.b64encode(data).decode('ascii')}


def _login_sites_metadata():
    try:
        from app import site_login, login_check
        status = {}
        try:
            status = site_login.status() or {}
        except Exception:
            status = {}
        sites = []
        seen = set()
        for s in site_login.SITES:
            sites.append({
                'site': s.key, 'name': s.name, 'url': s.url,
                'domains': list(s.domains), 'use': s.use or '',
                'common': s.key in site_login.COMMON,
                'logged_in': bool(status.get(s.key)),
            })
            seen.add(s.key)
        for key, info in status.items():
            if key in seen:
                continue
            s = site_login.get(key)
            if s is not None:
                sites.append({
                    'site': s.key, 'name': s.name, 'url': s.url,
                    'domains': list(s.domains), 'use': s.use or '',
                    'common': False, 'logged_in': True,
                })
        return {'ok': True, 'schemaVersion': 1, 'source': 'app.site_login', 'sites': sites}
    except Exception as e:
        _log('login_sites metadata fallback: ' + traceback.format_exc())
        return {'ok': False, 'schemaVersion': 1, 'source': 'unavailable', 'sites': [], 'error': _error(e)}


def _runtime_caps():
    version = ''
    try:
        from app import core_update as cu
        version = str(cu.bundled_version() or cu.current_version(block=False) or '')
    except Exception:
        pass
    sites = _login_sites_metadata()
    return {
        'ok': True,
        'schemaVersion': 1,
        'protocol': 'ohos-bridge-v1',
        'coreVersion': version,
        'whitelist': {
            'call': sorted(BRIDGE_CALL_WHITELIST),
            'rpc': sorted(RPC_CALL_WHITELIST),
        },
        'parseParams': sorted(PARSE_ARGS.keys()),
        'downloadParams': sorted(DOWNLOAD_ARGS.keys()),
        'resume': {'token': True, 'download': True},
        'clip': {'prepare': True, 'readBase64': True, 'maxChunkBytes': 2097152},
        'loginSites': sites.get('sites') if sites.get('ok') else [],
        'loginSitesSource': sites.get('source') if sites.get('ok') else 'unavailable',
    }


def _start_worker(target, arg):
    threading.Thread(target=target, args=(arg,), daemon=True).start()


def invoke(method, args):
    try:
        payload = json.loads(args or '{}')
        if not isinstance(payload, dict):
            payload = {}
    except Exception:
        payload = {}
    try:
        if method == 'poll':
            events = []
            while True:
                try:
                    events.append(EVENTS.get_nowait())
                except queue.Empty:
                    break
            return _reply({'ok': True, 'events': events})
        if method == 'init':
            return _reply(_do_init(payload))
        if method == 'set_speed_limit':
            return _reply(_set_speed_limit(payload))
        if method == 'login_sites':
            return _reply(_login_sites_metadata())
        if method == 'runtime_caps':
            return _reply(_runtime_caps())
        if method == 'set_proxy':
            raw = str(payload.get('proxy') or '').strip()[:500]
            if raw and not (raw.startswith('http://') or raw.startswith('https://') or raw.startswith('socks')):
                return _reply({'ok': False, 'error': '代理地址需以 http://、https:// 或 socks 开头'})
            STATE['proxy'] = raw
            ab = STATE.get('ab')
            if ab is not None:
                _install_proxy_patch(ab)
            return _reply({'ok': True})
        if method == 'rpc_submit':
            return _reply(_rpc_submit(payload))
        if method == 'rpc_take':
            return _reply(_rpc_take(payload))
        if method == 'extract_links':
            return _reply(extract_links_from_text(payload.get('text')))
        if method in ('parse', 'start_extract'):
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            if STATE['parse_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中（解析）'})
            try:
                payload = _validate_args(payload, PARSE_ARGS, 'parse')
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            raw = str(payload.get('url') or '')
            extracted = extract_links_from_text(raw)
            if not extracted['ok']:
                return _reply({'ok': False, 'error': extracted['error']})
            url = extracted['urls'][0]
            STATE['busy'] = True
            STATE['parse_busy'] = True
            STATE['cancel'] = False
            STATE['cancel_mode'] = ''
            payload['url'] = url
            payload.setdefault('probe', True)
            _start_worker(_parse_worker, payload)
            return _reply({'ok': True})
        if method in ('download', 'start_download'):
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            if STATE['download_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            try:
                payload = _validate_args(payload, DOWNLOAD_ARGS, 'download')
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            if not str(payload.get('key') or '').startswith('parse:') and not payload.get('reparse_url'):
                return _reply({'ok': False, 'error': '缺少解析结果'})
            STATE['busy'] = True
            STATE['download_busy'] = True
            STATE['cancel'] = False
            STATE['cancel_mode'] = ''
            _start_worker(_download_worker, payload)
            return _reply({'ok': True})
        if method == 'resume_token':
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            try:
                args = _validate_args(payload, RESUME_TOKEN_ARGS, 'resume_token')
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            ab = STATE.get('ab')
            fn = getattr(ab, 'video_resume_token', None)
            if not callable(fn):
                return _reply({'ok': False, 'error': '当前内核不支持恢复凭据'})
            token = fn(args['key'], args.get('choice') or '')
            return _reply({'ok': True, 'token': str(token or '')})
        if method == 'resume_download':
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            if STATE['download_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            try:
                payload = _validate_args(payload, RESUME_ARGS, 'resume_download')
                if not payload.get('token'):
                    return _reply({'ok': False, 'error': '缺少恢复凭据'})
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            STATE['busy'] = True
            STATE['download_busy'] = True
            STATE['cancel'] = False
            STATE['cancel_mode'] = ''
            _start_worker(_resume_worker, payload)
            return _reply({'ok': True})
        if method == 'clip_prepare':
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            try:
                payload = _validate_args(payload, CLIP_PREPARE_ARGS, 'clip_prepare')
                if payload['start'] < 0 or payload['end'] <= payload['start']:
                    raise ValueError('片段范围无效')
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            ab = STATE.get('ab')
            if not callable(getattr(ab, 'clip_prepare', None)):
                return _reply({'ok': False, 'error': '当前内核不支持片段读取'})
            STATE['cancel'] = False
            _start_worker(_clip_prepare_worker, payload)
            return _reply({'ok': True})
        if method == 'clip_read':
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            try:
                return _reply(_clip_read(payload))
            except Exception as e:
                return _reply({'ok': False, 'error': _error(e)})
        if method == 'clip_error':
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            try:
                args = _validate_args(payload, {'id': ('int', 0, True)}, 'clip_error')
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            ab = STATE.get('ab')
            raw = ab.clip_error(args['id']) if callable(getattr(ab, 'clip_error', None)) else ''
            return _reply({'ok': True, 'error': str(raw or '')})
        if method == 'clip_close':
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            try:
                args = _validate_args(payload, {'id': ('int', 0, True)}, 'clip_close')
            except ValueError as e:
                return _reply({'ok': False, 'error': _error(e)})
            ab = STATE.get('ab')
            if callable(getattr(ab, 'clip_close', None)):
                ab.clip_close(args['id'])
            return _reply({'ok': True})
        if method == 'cancel':
            STATE['cancel'] = True
            STATE['cancel_mode'] = 'pause' if payload.get('mode') == 'pause' else 'cancel'
            return _reply({'ok': True})
        if method == 'status':
            return _reply({'ok': True, 'busy': bool(STATE['parse_busy'] or STATE['download_busy']),
                           'parse_busy': bool(STATE['parse_busy']),
                           'download_busy': bool(STATE['download_busy']),
                           'keys': len(STATE['keys']), 'pinned': len(STATE['pins']),
                           'ready': bool(STATE['ready'])})
        if method == 'pin_task_key':
            task_id = str(payload.get('task_id') or '')
            key = str(payload.get('key') or '')
            with KEYS_LOCK:
                ok = _pin_task_key_locked(task_id, key)
            return _reply({'ok': ok, 'error': '' if ok else '解析结果已失效，请重新解析'})
        if method == 'unpin_task_key':
            with KEYS_LOCK:
                _unpin_task_key_locked(str(payload.get('task_id') or ''))
            return _reply({'ok': True})
        if method == 'release_keys':
            if STATE['download_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            with KEYS_LOCK:
                ab = STATE['ab']
                pinned = set(STATE['pins'].values())
                keep = [k for k in STATE['keys'] if k in pinned]
                released_count = 0
                for key in list(STATE['keys']):
                    if key in pinned:
                        continue
                    try:
                        ab.release_result(key)
                    except Exception:
                        pass
                    released_count += 1
                STATE['keys'] = keep
            return _reply({'ok': True, 'released': released_count, 'pinned': len(keep)})
        ab = STATE['ab']
        if ab is not None and method == 'call' and payload.get('name'):
            cname = str(payload['name'])
            if cname not in BRIDGE_CALL_WHITELIST:
                return _reply({'ok': False, 'error': '接口未授权'})
            fn = getattr(ab, cname, None)
            if not callable(fn):
                return _reply({'ok': False, 'error': '未知接口'})
            values = payload.get('args') or {}
            if not isinstance(values, dict):
                return _reply({'ok': False, 'error': '接口参数必须是对象'})
            try:
                inspect.signature(fn).bind(**values)
            except (TypeError, ValueError) as e:
                return _reply({'ok': False, 'error': '参数与接口不兼容: ' + _error(e)})
            return _reply({'ok': True, 'result': fn(**values)})
        return _reply({'ok': False, 'error': '未知方法'})
    except Exception as e:
        _log(method + ' invoke error: ' + traceback.format_exc())
        return _reply({'ok': False, 'error': _error(e)})
