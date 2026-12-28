"""HarmonyOS JSON gateway over the original Android bridge (pure Python).

NAPI `invoke(method, argsJSON)` calls `invoke()` on this module; workers push
events that the ArkUI page collects with `poll`.
"""
import json
import os
import queue
import threading
import time
import traceback

EVENTS = queue.Queue()
STATE = {
    'ready': False, 'busy': False, 'cancel': False, 'ab': None,
    'files_dir': '', 'cache_dir': '', 'downloads': '', 'keys': [],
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


def _remember_keys(data):
    """Retain parsed results across parse calls so queued/repeated downloads
    can still use their original keys. Oldest keys are released only after the
    bounded cache grows too large (and never while a worker is running)."""
    with KEYS_LOCK:
        ab = STATE['ab']
        for key in _collect_keys(data):
            if key not in STATE['keys']:
                STATE['keys'].append(key)
        while len(STATE['keys']) > MAX_KEYS:
            old = STATE['keys'].pop(0)
            try:
                ab.release_result(old)
            except Exception:
                pass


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
            reparsed = json.loads(ab.parse(url=str(payload['reparse_url']), probe=True,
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
            emit(event='progress', task_id=task_id, done=0, total=0, speed=0, stage='已核对原链接，准备续传…')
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
        if method in ('parse', 'start_extract'):
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            if STATE['parse_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中（解析）'})
            url = str(payload.get('url') or '').strip()
            if not url:
                return _reply({'ok': False, 'error': '链接为空'})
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
                           'keys': len(STATE['keys']), 'ready': bool(STATE['ready'])})
        if method == 'release_keys':
            if STATE['download_busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            with KEYS_LOCK:
                ab = STATE['ab']
                for key in STATE['keys']:
                    try:
                        ab.release_result(key)
                    except Exception:
                        pass
                STATE['keys'] = []
            return _reply({'ok': True})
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
