#!/usr/bin/env python3
"""离线回归：统一链接提取（加载真实 python/bridge.py 与上游 app/core/links.py）。"""
import importlib.util
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location('linkdown_bridge_under_test', os.path.join(ROOT, 'python', 'bridge.py'))
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)
extract = bridge.extract_links_from_text
checks = 0


def expect(name, text, urls, ok=None):
    global checks
    checks += 1
    got = extract(text)
    want_ok = bool(urls) if ok is None else ok
    assert got['ok'] == want_ok, (name, got)
    assert got['urls'] == urls, (name, got['urls'], urls)
    if not want_ok:
        assert got['error'] and any('\u4e00' <= c <= '\u9fff' for c in got['error']), (name, got['error'])
    else:
        assert got['error'] == '', (name, got['error'])


bili = 'https://b23.tv/BV1eG1ZzJE8d'
expect('01 用户原始分享文本（尾部NBSP）',
       '【【沉浸式开箱】华为nova"也阔了"？-哔哩哔哩】 ' + bili + '\u00a0', [bili])
expect('02 纯链接', bili, [bili])
expect('03 分享文案换行', '快来看看这个视频！\n' + bili + '\n复制链接打开哔哩哔哩观看。', [bili])
expect('04 尾部中文标点', '看看这个视频：' + bili + '。', [bili])
expect('05 多链接混合文本',
       '🎬 合集\u3000' + bili + '，下一个: https://example.com/watch?v=a%20b&t=12#frag；'
       '还有 http://example.org/path_(cut)/ 推荐！',
       [bili, 'https://example.com/watch?v=a%20b&t=12#frag', 'http://example.org/path_(cut)/'])
expect('06 相同链接重复出现', bili + ' ' + bili + '\n' + bili, [bili])
long_url = 'https://example.com/video.m3u8?token=AbC%2F123&sig=xYz%3D%3D&p=2&q=%E4%B8%AD%E6%96%87#part-2'
expect('07 完整查询参数长链接', '视频地址：' + long_url + ' 请及时保存', [long_url])
expect('08a 空文本', '', [], ok=False)
expect('08b 空白文本', ' \u3000\u00a0\n\t ', [], ok=False)
expect('08c 没有链接的普通文字', '这是一段普通文字，没有链接。', [], ok=False)
expect('09 Emoji/Unicode空白/不可见字符',
       '😀\u200b\u3000【标题】\u00a0' + bili + '\u200d\u00a0\t', [bili])
expect('10 含提取码的网盘分享文本',
       '通过网盘分享的文件：资料\n链接：https://pan.baidu.com/s/1AbCdEfGh?pwd=12ab 提取码：12ab\n--来自百度网盘',
       ['https://pan.baidu.com/s/1AbCdEfGh?pwd=12ab'])
expect('11 不同分P/不同查询参数不能误合并',
       'https://example.com/v?p=1&sign=AA https://example.com/v?p=2&sign=BB https://example.com/v?p=1&sign=AA',
       ['https://example.com/v?p=1&sign=AA', 'https://example.com/v?p=2&sign=BB'])
expect('12 标题在链接后', bili + ' 快来看看吧 https://www.youtube.com/watch?v=dQw4w9WgXcQ', [bili, 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'])
expect('13 引号/书名号/括号内链接', '《【「' + bili + '」】》', [bili])
expect('14 平衡括号保留', 'https://example.com/movie_(cut) 和 (见 https://example.com/x)', ['https://example.com/movie_(cut)', 'https://example.com/x'])
expect('15 裸BV号按位置补全（不同形态不强行合并）', 'BV1eG1ZzJE8d 以及 ' + bili, ['https://www.bilibili.com/video/BV1eG1ZzJE8d', bili])
expect('16 磁力链接与普通链接保序',
       'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Re:Zero 普通视频 https://example.com/a.mp4',
       ['magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Re:Zero', 'https://example.com/a.mp4'])
expect('17 迅雷专用链接展开', 'thunder://QUFodHRwOi8vZXhhbXBsZS5jb20vYS5tcDRaWg==', ['http://example.com/a.mp4'])
expect('18 常见平台分享文案', '【抖音】https://v.douyin.com/abc123/ 复制打开\n微博 https://weibo.com/123/AbC?type=comment',
       ['https://v.douyin.com/abc123/', 'https://weibo.com/123/AbC?type=comment'])
print('OK: link extraction tests (' + str(checks) + ' cases)')
