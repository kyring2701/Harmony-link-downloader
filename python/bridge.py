"""HarmonyOS JSON gateway over the original Android bridge (pure Python).

NAPI `invoke(method, argsJSON)` calls `invoke()` on this module; workers push
events that the ArkUI page collects with `poll`.
"""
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
    'collection_entries', 'collection_more', 'cover', 'history_add', 'history_clear',
    'history_delete', 'history_delete_selected', 'history_details', 'history_item',
    'history_list', 'history_move', 'history_outputs', 'history_rename',
    'history_sections', 'history_targets', 'parse_clear', 'parse_counts', 'parse_delete',
    'parse_list', 'parse_move', 'parse_rename', 'parsed_details', 'section_create',
    'section_delete', 'set_codec_pref', 'set_connections', 'set_show_hdr',
    'help_json', 'core_info', 'core_reset',
})
RPC_CALL_WHITELIST = frozenset({
    'qr_poll', 'bili_status', 'qr_start', 'bili_logout',
    'bili_favorites', 'site_cookies_save', 'cookies_status', 'cookies_clear',
    'logins_check', 'login_test', 'cookies_preview', 'cookies_accept',
    'core_info', 'core_latest', 'core_reset', 'app_check',
    'comments_fetch', 'comments_status', 'comments_cancel', 'danmaku_prepare',
})
INTERNAL_RPC_NAMES = frozenset({'comments_status', 'comments_cancel'})


class _CommentsCallback:
    def is_cancelled(self):
        return bool(STATE.get('comments_cancel'))

    def on_progress(self, raw):
        try:
            STATE['comments_progress'] = json.loads(raw)
        except Exception:
            STATE['comments_progress'] = {'message': str(raw)[:200]}


def _run_comments_job(job):
    job_id = job['id']
    try:
        ab = STATE['ab']
        values = dict(job.get('args') or {})
        values['callback'] = _CommentsCallback()
        STATE['comments_cancel'] = False
        STATE['comments_progress'] = {}
        result = ab.comments_fetch(**values)
        result = json.loads(json.dumps(result, ensure_ascii=False))
        entry = {'ok': True, 'state': 'done', 'result': result, 'error': ''}
    except Exception as e:
        _log('rpc comments_fetch error: ' + traceback.format_exc())
        entry = {'ok': False, 'state': 'error', 'result': None, 'error': _error(e)}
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
                result = {'progress': STATE.get('comments_progress') or {},
                          'cancel_requested': bool(STATE.get('comments_cancel'))}
                entry = {'ok': True, 'state': 'done', 'result': result, 'error': ''}
                with RPC_LOCK:
                    RPC_RESULTS[job_id] = entry
                continue
            if job['name'] == 'comments_cancel':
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
    name = str(payload.get('name') or '')
    if name not in RPC_CALL_WHITELIST:
        return {'ok': False, 'id': '', 'error': '接口未授权'}
    ab = STATE['ab']
    if ab is None:
        return {'ok': False, 'id': '', 'error': '内核尚未初始化'}
    fn = getattr(ab, name, None)
    if name not in INTERNAL_RPC_NAMES and not callable(fn):
        return {'ok': False, 'id': '', 'error': '未知接口'}
    with RPC_LOCK:
        RPC_SEQ += 1
        job_id = 'rpc-' + str(RPC_SEQ)
        RPC_RESULTS[job_id] = {'ok': True, 'state': 'pending', 'result': None, 'error': ''}
        if not RPC_WORKER_STARTED:
            RPC_WORKER_STARTED = True
            threading.Thread(target=_rpc_worker, daemon=True).start()
    RPC_JOBS.put({'id': job_id, 'name': name, 'args': payload.get('args')})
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
        raw = ab.parse(url=url, probe=True, note=None, playlet='', private_pick='')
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


def _pick_restart_index(video, payload):
    idx = int(payload.get('index') or 0)
    options = video.get('options') or []
    choice = str(payload.get('choice') or '')
    if choice and isinstance(options, list):
        for i, opt in enumerate(options):
            if isinstance(opt, dict) and str(opt.get('choice') or '') == choice:
                return i
    tag = str(payload.get('tag') or '')
    if tag and isinstance(options, list):
        for i, opt in enumerate(options):
            if isinstance(opt, dict) and str(opt.get('tag') or '') == tag:
                return i
    return idx


def _download_worker(payload):
    task_id = str(payload.get('task_id') or '')
    try:
        ab = STATE['ab']
        key = str(payload.get('key') or '')
        if payload.get('reparse_url'):
            emit(event='progress', task_id=task_id, done=0, total=0, speed=0, stage='重新解析原链接…')
            extracted = extract_links_from_text(str(payload['reparse_url']))
            if not extracted['ok']:
                raise RuntimeError(extracted['error'])
            reparsed = json.loads(ab.parse(url=extracted['urls'][0], probe=True,
                                            note=None, playlet='', private_pick=''))
            _remember_keys(reparsed)
            if reparsed.get('error'):
                raise RuntimeError(str(reparsed['error']))
            video = reparsed
            videos = reparsed.get('videos')
            if isinstance(videos, list) and videos and not reparsed.get('key'):
                video = videos[0]
            if not isinstance(video, dict) or not str(video.get('key') or '').startswith('parse:'):
                raise RuntimeError('重新解析未返回可下载视频')
            key = str(video['key'])
            payload['key'] = key
            picked = _pick_restart_index(video, payload)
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
        os.makedirs(out_dir, exist_ok=True)
        index = payload.get('index')
        choice = payload.get('choice')
        choice_arg = choice if isinstance(choice, str) and choice else (
            index if isinstance(index, str) and index else int(index or 0))
        raw = ab.download(key, choice_arg, out_dir,
                          _Callback(task_id), bool(payload.get('want_subs', True)),
                          str(payload.get('pick') or ''))
        data = json.loads(raw)
        data['task_dir'] = out_dir
        data['key'] = key
        data['index'] = int(payload.get('index') or 0) if isinstance(payload.get('index'), int) else (choice_arg if isinstance(choice_arg, int) else 0)
        data['choice'] = str(payload.get('choice') or '') if isinstance(payload.get('choice'), str) else ''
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
            _start_worker(_parse_worker, payload)
            return _reply({'ok': True})
        if method in ('download', 'start_download'):
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            if STATE['download_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            if not str(payload.get('key') or '').startswith('parse:') and not payload.get('reparse_url'):
                return _reply({'ok': False, 'error': '缺少解析结果'})
            STATE['busy'] = True
            STATE['download_busy'] = True
            STATE['cancel'] = False
            STATE['cancel_mode'] = ''
            _start_worker(_download_worker, payload)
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
            return _reply({'ok': True, 'result': fn(**values) if isinstance(values, dict) else fn(*values)})
        return _reply({'ok': False, 'error': '未知方法'})
    except Exception as e:
        _log(method + ' invoke error: ' + traceback.format_exc())
        return _reply({'ok': False, 'error': _error(e)})
