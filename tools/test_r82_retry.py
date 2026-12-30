#!/usr/bin/env python3
"""Regression test: a flaky direct download that makes a little progress each round
must not retry forever (R8.2 fail-mid bug). Loads the real bridge_download.py with stubs."""
import importlib.util
import json
import pathlib
import sys
import tempfile
import types
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


def load_module():
    class Frag:
        dead = offline = False
        def next_round(self): pass
        def can_skip(self): return False
    class Starved(Exception):
        pass
    class ChangedPart(Exception):
        pass
    class Opt:
        tag = 'hd'
        kind = 'video'
        streams = []
    class FakeResults(types.ModuleType):
        def selection(self, key, index):
            return {'id': 'fail-mid', 'title': 'fail-mid', 'extractor_key': 'Generic', 'formats': []}, [Opt()], 0
    parse = FakeResults('parse_results')
    parse._choice = lambda opt: opt.tag
    sys.modules['parse_results'] = parse

    app = types.ModuleType('app')
    app.__path__ = []
    fastdl = types.ModuleType('app.fastdl')
    fastdl.Starved = Starved
    fastdl.ChangedPart = ChangedPart
    fastdl.ChangedStream = type('ChangedStream', (Exception,), {})
    fastdl.DownloadFailed = type('DownloadFailed', (Exception,), {})
    app.fastdl = fastdl
    sys.modules['app'] = app
    sys.modules['app.fastdl'] = fastdl

    class Callback:
        def __init__(self):
            self.top = 0
            self.now = (0, 0)
        def on_progress(self, done, total, speed, stage=''):
            self.now = (done, total)
            self.top = max(self.top, done)
        def on_retry(self, text): pass
        def say(self, text): pass
        def restart(self, text): self.top = 0
        def is_cancelled(self): return False

    calls = {'n': 0}
    class Core:
        fragfix = types.SimpleNamespace(FragState=Frag)
        def retry_reason(self, text): return '网络中断'
        def _retry_sleep(self, tries): return 0
        def friendly_error(self, e, url=None): return ('下载失败：' + str(e), '')
    class BridgeBridge:
        _core = Core()
        _NET_WAIT = 180
        _fixed_quality = staticmethod(lambda info: False)
        @staticmethod
        def _download_option(info, cand, out_dir, callback, frag, plain=False, known=None):
            calls['n'] += 1
            if calls['n'] > 30:
                raise SystemExit('unbounded retry: more than 30 rounds')
            callback.on_progress(calls['n'] * 262144, calls['n'] * 262144, 1000, '')
            raise ConnectionError('connection reset mid-stream')
    ab = types.ModuleType('android_bridge')
    ab._core = BridgeBridge._core
    ab._download_option = BridgeBridge._download_option
    ab._NET_WAIT = BridgeBridge._NET_WAIT
    ab._fixed_quality = BridgeBridge._fixed_quality
    sys.modules['android_bridge'] = ab

    spec = importlib.util.spec_from_file_location('bd_under_test', ROOT / 'android/app/src/main/python/bridge_download.py')
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    mod._fallback_options = lambda options, opt: []
    mod._try_later = lambda e, half=True: True
    mod._answers = lambda *a, **k: False
    mod._half_done = lambda out_dir: True
    return mod, Callback(), calls


class BoundedRetryTest(unittest.TestCase):
    def test_progress_growth_does_not_retry_forever(self):
        mod, cb, calls = load_module()
        with tempfile.TemporaryDirectory() as d:
            result = json.loads(mod.download('parse:x', 0, d, cb, want_subs=False))
        self.assertIn('error', result)
        self.assertEqual(bool(result.get('cancelled')), False)
        self.assertLessEqual(calls['n'], 30)
        self.assertGreaterEqual(calls['n'], 13)
        self.assertTrue(cb.top > 0)


if __name__ == '__main__':
    unittest.main(verbosity=2)
