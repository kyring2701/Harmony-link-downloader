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
}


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
    def is_cancelled(self):
        return bool(STATE['cancel'])

    def on_progress(self, done, total, speed, stage):
        emit(event='progress', done=int(done or 0), total=int(total or 0),
             speed=int(speed or 0), stage=str(stage or ''))

    def on_retry(self, text):
        emit(event='progress', done=0, total=0, speed=0, stage=str(text or ''))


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


def _release_old():
    ab = STATE['ab']
    for key in STATE['keys']:
        try:
            ab.release_result(key)
        except Exception:
            pass
    STATE['keys'] = []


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


def _parse_worker(url):
    try:
        ab = STATE['ab']
        raw = ab.parse(url=url, probe=True, note=None, playlet='', private_pick='')
        data = json.loads(raw)
        STATE['keys'] = _collect_keys(data)
        _log('parse ok keys=' + ','.join(STATE['keys']))
        emit(event='parsed', data=data)
    except Exception as e:
        _log('parse error: ' + traceback.format_exc())
        emit(event='error', message=_error(e))
    finally:
        STATE['busy'] = False


def _download_worker(payload):
    try:
        ab = STATE['ab']
        out_dir = payload.get('out_dir') or os.path.join(
            STATE['downloads'], time.strftime('%Y%m%d-%H%M%S') + '-%03d' % (int(time.time() * 1000) % 1000))
        os.makedirs(out_dir, exist_ok=True)
        raw = ab.download(str(payload['key']), int(payload.get('index') or 0), out_dir,
                          _Callback(), bool(payload.get('want_subs', True)),
                          str(payload.get('pick') or ''))
        data = json.loads(raw)
        data['task_dir'] = out_dir
        _log('download done: ' + json.dumps(data, ensure_ascii=False)[:1000])
        emit(event='download_done', data=data)
    except Exception as e:
        _log('download error: ' + traceback.format_exc())
        emit(event='error', message=_error(e))
    finally:
        STATE['busy'] = False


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
            if STATE['busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            url = str(payload.get('url') or '').strip()
            if not url:
                return _reply({'ok': False, 'error': '链接为空'})
            _release_old()
            _drain()
            STATE['busy'] = True
            STATE['cancel'] = False
            _start_worker(_parse_worker, url)
            return _reply({'ok': True})
        if method in ('download', 'start_download'):
            if not STATE['ready']:
                return _reply({'ok': False, 'error': '内核尚未初始化'})
            if STATE['busy']:
                return _reply({'ok': False, 'error': '已有任务进行中'})
            if not str(payload.get('key') or '').startswith('parse:'):
                return _reply({'ok': False, 'error': '缺少解析结果'})
            _drain()
            STATE['busy'] = True
            STATE['cancel'] = False
            _start_worker(_download_worker, payload)
            return _reply({'ok': True})
        if method == 'cancel':
            STATE['cancel'] = True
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
