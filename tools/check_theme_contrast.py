#!/usr/bin/env python3
"""R8 主题可读性审计：按 WCAG 2.1 相对亮度检查正文/状态文字与背景 token 对比度。"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAIRS = [
    (text, bg, 4.5)
    for text in ("ds_text_primary", "ds_text_secondary", "ds_text_tertiary", "ds_text_body", "ds_text_muted")
    for bg in ("ds_page_bg", "ds_card_bg", "ds_chip_bg", "ds_selected_bg", "ds_input_bg")
] + [
    ("ds_primary_text", bg, 4.5) for bg in ("ds_page_bg", "ds_card_bg", "ds_chip_bg", "ds_selected_bg")
] + [
    ("ds_on_primary", "ds_button", 4.5),
    ("ds_success_text", "ds_card_bg", 4.5),
    ("ds_warning_text", "ds_warning_bg", 4.5),
    ("ds_error_text", "ds_error_bg_soft", 4.5),
    ("ds_text_muted", "ds_card_bg", 4.5),
]


def rgb(value):
    value = value.lstrip("#")
    if len(value) == 8:
        value = value[2:]
    return tuple(int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def luminance(hex_color):
    def channel(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = rgb(hex_color)
    return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)


def ratio(fg, bg):
    a, b = luminance(fg), luminance(bg)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def main():
    failures = []
    rows = 0
    for mode in ("base", "dark"):
        path = ROOT / f"entry/src/main/resources/{mode}/element/color.json"
        tokens = {item["name"]: item["value"] for item in json.loads(path.read_text(encoding="utf-8"))["color"]}
        worst = 99.0
        for fg, bg, minimum in PAIRS:
            if fg not in tokens or bg not in tokens:
                failures.append(f"{mode}: missing token {fg}/{bg}")
                continue
            value = ratio(tokens[fg], tokens[bg])
            rows += 1
            worst = min(worst, value)
            if value + 1e-6 < minimum:
                failures.append(f"{mode}: {fg} on {bg} = {value:.2f} < {minimum:.1f}")
        print(f"{mode}: checked {len(PAIRS)} pairs, worst {worst:.2f}:1")
    if failures:
        print("\n".join("FAIL " + x for x in failures))
        return 1
    print(f"OK: {rows} contrast pairs meet WCAG AA")
    return 0


if __name__ == "__main__":
    sys.exit(main())
