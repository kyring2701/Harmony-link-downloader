#!/usr/bin/env python3
"""FastDownloader (multi-connection direct download) live speed-limit checks.

Runs against a local HTTP Range server; no network or device required.
Verifies actual bytes/time for unlimited, 256 KB/s, 1 MB/s, a limit change
mid-download, and restoring the preference when the limit is cleared.
"""
import os
import pathlib
import sys
import tempfile
import threading
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from app import fastdl  # noqa: E402

SIZE = 24 * 1024 * 1024
DATA = os.urandom(SIZE)
_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def _size(self):
        from urllib.parse import urlparse, parse_qs
        q = parse_qs(urlparse(self.path).query)
        return int(q.get("size", [str(SIZE)])[0])

    def do_HEAD(self):
        self.send_response(200)
        self.send_header("Content-Length", str(self._size()))
        self.send_header("Accept-Ranges", "bytes")
        self.end_headers()

    def do_GET(self):
        rng = self.headers.get("Range")
        size = self._size()
        start, end = 0, size - 1
        if rng and rng.startswith("bytes="):
            a, _, b = rng[6:].partition("-")
            start = int(a)
            end = int(b) if b else size - 1
            end = min(end, size - 1)
            self.send_response(206)
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        else:
            self.send_response(200)
        body = DATA[start:end + 1]
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Accept-Ranges", "bytes")
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass


def download(server, size_mb):
    """Return (bytes, seconds, progress_timeline) for one fresh transfer."""
    total = size_mb * 1024 * 1024
    path = tempfile.mktemp(prefix="fastdl-", suffix=".bin")
    samples = []
    t0 = time.monotonic()

    def on_progress(done, total_bytes, speed):
        samples.append((time.monotonic() - t0, done))

    transfer = fastdl.FastDownloader(
        [f"http://127.0.0.1:{server.server_port}/blob.bin?size={total}"], {}, path,
        lambda url, headers: _OPENER.open(
            urllib.request.Request(url, headers=headers), timeout=30),
        on_progress=on_progress, connections=8, chunk_size=4 * 1024 * 1024,
        total_hint=total, min_split=1024 * 1024, media=True)
    transfer.run()
    elapsed = time.monotonic() - t0
    got = os.path.getsize(path)
    os.unlink(path)
    return got, elapsed, samples


def rate_window(samples, a, b):
    """Actual KiB/s between timeline points a and b (relative seconds)."""
    pa = min(samples, key=lambda s: abs(s[0] - a))
    pb = min(samples, key=lambda s: abs(s[0] - b))
    if pb[0] <= pa[0]:
        return 0.0
    return (pb[1] - pa[1]) / (pb[0] - pa[0]) / 1024.0


def main():
    srv = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    srv.daemon_threads = True
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        fastdl.set_rate_limit(0)
        got, sec, _ = download(srv, 12)
        assert got == 12 * 1024 * 1024, got
        unlimited = got / sec / 1024.0
        print(f"fastdl unlimited: {unlimited:.0f} KiB/s ({sec:.2f}s)")
        assert unlimited > 20000, unlimited

        for kb in (256, 1024):
            fastdl.set_rate_limit(kb * 1024)
            got, sec, samples = download(srv, 8 if kb == 256 else 16)
            assert got == (8 if kb == 256 else 16) * 1024 * 1024, got
            # 稳态窗口：跳过开头 2 秒和结束前 2 秒（结束前速度会因分片收尾波动）
            a, b = 2.0, max(3.0, sec - 2.0)
            avg = rate_window(samples, a, b)
            overall = got / sec / 1024.0
            print(f"fastdl {kb} KiB/s: window {avg:.1f} KiB/s, overall {overall:.1f} KiB/s, {sec:.2f}s")
            assert 0.75 * kb <= avg <= 1.15 * kb, (kb, avg)

        # 动态改变限速：1 MB/s 开始，~2 秒后改成 256 KiB/s，再 ~2.5 秒后解除。
        fastdl.set_rate_limit(1024 * 1024)
        total = 8 * 1024 * 1024
        path = tempfile.mktemp(prefix="fastdl-dyn-", suffix=".bin")
        samples = []
        marks = {}
        t0 = time.monotonic()

        def on_progress(done, total_bytes, speed):
            samples.append((time.monotonic() - t0, done))
            el = time.monotonic() - t0
            if "on" not in marks and el >= 2.0:
                marks["on"] = el
                fastdl.set_rate_limit(256 * 1024)
            elif "on" in marks and "off" not in marks and el >= marks["on"] + 2.5:
                marks["off"] = el
                fastdl.set_rate_limit(0)

        transfer = fastdl.FastDownloader(
            [f"http://127.0.0.1:{srv.server_port}/blob.bin?size={total}"], {}, path,
            lambda url, headers: _OPENER.open(
                urllib.request.Request(url, headers=headers), timeout=30),
            on_progress=on_progress, connections=8, chunk_size=4 * 1024 * 1024,
            total_hint=total, min_split=1024 * 1024, media=True)
        transfer.run()
        sec = time.monotonic() - t0
        got = os.path.getsize(path)
        os.unlink(path)
        assert got == total, got
        early = rate_window(samples, 0.5, 1.5)
        limited = rate_window(samples, marks["on"] + 0.4, marks["off"] - 0.1)
        late = rate_window(samples, marks["off"] + 0.2, max(marks["off"] + 0.4, sec - 0.1))
        print(f"fastdl dynamic: 1024 {early:.0f} -> 256 {limited:.1f} -> unlimited {late:.0f} KiB/s ({sec:.2f}s)")
        assert 800 <= early <= 1150 and 0.6 * 256 <= limited <= 1.25 * 256 and late > 1500, (early, limited, late)
        assert fastdl._rate_bps == 0
        print("OK: fastdl live speed-limit checks passed")
    finally:
        fastdl.set_rate_limit(0)
        srv.shutdown()


if __name__ == "__main__":
    main()
