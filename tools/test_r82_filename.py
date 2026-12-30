#!/usr/bin/env python3
"""Regression tests for R8.2 direct-link duplicate extension filenames."""
import os
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from test_r82_retry import load_module  # noqa: E402


class DuplicateExtensionTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mod = load_module()[0]

    def test_mp4_mp4_is_collapsed(self):
        with tempfile.TemporaryDirectory() as d:
            src = os.path.join(d, 'pausesafe.mp4.mp4')
            pathlib.Path(src).write_bytes(b'video-data')
            self.assertEqual(self.mod._drop_duplicate_extension(src), os.path.join(d, 'pausesafe.mp4'))
            self.assertFalse(os.path.exists(src))
            self.assertEqual(pathlib.Path(d, 'pausesafe.mp4').read_bytes(), b'video-data')

    def test_only_last_repeated_extension_is_collapsed_case_insensitive(self):
        with tempfile.TemporaryDirectory() as d:
            src = os.path.join(d, '我的视频.2024.MP4.mp4')
            pathlib.Path(src).write_bytes(b'x')
            self.assertEqual(self.mod._drop_duplicate_extension(src), os.path.join(d, '我的视频.2024.MP4'))
            self.assertTrue(os.path.exists(os.path.join(d, '我的视频.2024.MP4')))

    def test_partial_and_unique_names_untouched(self):
        with tempfile.TemporaryDirectory() as d:
            for name in ('a.mp4.part', 'a.mp4', 'a.webm.mp4', 'a.1080.mp4'):
                p = os.path.join(d, name)
                pathlib.Path(p).write_bytes(b'x')
                self.assertEqual(self.mod._drop_duplicate_extension(p), p)
                self.assertTrue(os.path.exists(p))

    def test_existing_target_is_never_overwritten(self):
        with tempfile.TemporaryDirectory() as d:
            src = os.path.join(d, 'a.mp4.mp4')
            dst = os.path.join(d, 'a.mp4')
            pathlib.Path(src).write_bytes(b'new')
            pathlib.Path(dst).write_bytes(b'keep')
            self.assertEqual(self.mod._drop_duplicate_extension(src), src)
            self.assertEqual(pathlib.Path(dst).read_bytes(), b'keep')
            self.assertEqual(pathlib.Path(src).read_bytes(), b'new')


if __name__ == '__main__':
    unittest.main(verbosity=2)
