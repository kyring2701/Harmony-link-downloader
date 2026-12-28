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

EVENTS = queue.Queue()
STATE = {
    'ready': False, 'busy': False, 'cancel': False, 'ab': None,
    'files_dir': '', 'cache_dir': '', 'downloads': '', 'keys': [],
    'pins': {},
    'cancel_mode': '', 'parse_busy': False, 'download_busy': False,
}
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
    ab.set_media_caps(_MediaCaps())
    ab.set_connections(int(payload.get('connections') or 8))
    ab.set_codec_pref(str(payload.get('codec_pref') or 'compat'))
    ab.set_show_hdr(bool(payload.get('show_hdr', True)))
    STATE.update(ready=True, ab=ab, files_dir=files, cache_dir=cache,
                 downloads=os.path.join(files, 'downloads'))
    os.makedirs(STATE['downloads'], exist_ok=True)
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
            payload['index'] = _pick_restart_index(video, payload)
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
        if isinstance(choice_arg, int):
            data['index'] = choice_arg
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
            fn = getattr(ab, str(payload['name']), None)
            if not callable(fn):
                return _reply({'ok': False, 'error': '未知接口'})
            values = payload.get('args') or {}
            return _reply({'ok': True, 'result': fn(**values) if isinstance(values, dict) else fn(*values)})
        return _reply({'ok': False, 'error': '未知方法'})
    except Exception as e:
        _log(method + ' invoke error: ' + traceback.format_exc())
        return _reply({'ok': False, 'error': _error(e)})
