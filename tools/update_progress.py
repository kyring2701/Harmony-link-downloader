#!/usr/bin/env python3
"""Generate porting progress visuals, README sections and PARITY.md from one ledger.

Authority: docs/porting_status.json
Generated:
  - docs/PARITY.md
  - docs/FEATURES.md
  - docs/assets/porting-progress-compact.svg
  - docs/assets/porting-progress.svg
  - docs/assets/module-progress.svg
  - README.md blocks between STATS / FEATURES markers

Usage:
  python3 tools/update_progress.py
  python3 tools/update_progress.py --check
"""
from __future__ import annotations

import argparse
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "docs/porting_status.json"
README = ROOT / "README.md"
PARITY = ROOT / "docs/PARITY.md"
FEATURES = ROOT / "docs/FEATURES.md"
COMPACT_SVG = ROOT / "docs/assets/porting-progress-compact.svg"
PORTING_SVG = ROOT / "docs/assets/porting-progress.svg"
MODULE_SVG = ROOT / "docs/assets/module-progress.svg"

IMPL_WEIGHT = {"complete": 1.0, "partial": 0.5, "none": 0.0}
IMPL_ALLOWED = set(IMPL_WEIGHT)
SIM_ALLOWED = {"verified", "partial", "unverified"}
DEV_ALLOWED = {"verified", "partial", "unverified"}

IMPL_LABEL = {"complete": "已实现", "partial": "部分实现", "none": "未实现"}
IMPL_ICON = {"complete": "🟢", "partial": "🟡", "none": "🔴"}
SIM_LABEL = {"verified": "✅ 完整验证", "partial": "🟡 部分验证", "unverified": "— 未验证"}
DEV_LABEL = {"verified": "✅ 已验证", "partial": "🟡 部分验证", "unverified": "— 未验证"}


def esc(value) -> str:
    return html.escape(str(value), quote=True)


def pct(score: float, count: int) -> float:
    return round(100.0 * score / count, 1) if count else 0.0


def fmt_pct(value: float) -> str:
    return f"{value:.1f}%"


def fmt_score(value: float) -> str:
    return f"{value:g}"


def load_data() -> dict:
    data = json.loads(DATA.read_text(encoding="utf-8"))
    errors: list[str] = []
    modules = data.get("modules", [])
    features = data.get("features", [])
    module_ids = [m.get("id") for m in modules]
    if len(module_ids) != len(set(module_ids)):
        errors.append("duplicate module id")
    module_set = set(module_ids)
    seen: set[str] = set()
    for f in features:
        fid = f.get("id", "?")
        if fid in seen:
            errors.append(f"{fid}: duplicate feature id")
        seen.add(fid)
        if f.get("module") not in module_set:
            errors.append(f"{fid}: unknown module {f.get('module')!r}")
        if f.get("implementation") not in IMPL_ALLOWED:
            errors.append(f"{fid}: invalid implementation {f.get('implementation')!r}")
        if f.get("simulator") not in SIM_ALLOWED:
            errors.append(f"{fid}: invalid simulator {f.get('simulator')!r}")
        if f.get("device") not in DEV_ALLOWED:
            errors.append(f"{fid}: invalid device {f.get('device')!r}")
        if bool(f.get("plan_scope")) == bool(f.get("deferred")):
            errors.append(f"{fid}: plan_scope and deferred must be opposite")
        for key in ("title", "original", "evidence", "limits", "paths_android", "paths_harmony"):
            if not str(f.get(key, "")).strip():
                errors.append(f"{fid}: empty {key}")
        if f.get("simulator") == "verified":
            if f.get("implementation") != "complete":
                errors.append(f"{fid}: simulator verified requires complete implementation")
            if "通过" not in str(f.get("evidence", "")):
                errors.append(f"{fid}: simulator verified requires 通过 evidence")
        if f.get("device") == "verified" and f.get("implementation") != "complete":
            errors.append(f"{fid}: device verified requires complete implementation")
    if not features:
        errors.append("no features")
    if errors:
        raise SystemExit("porting_status.json validation failed:\n  " + "\n  ".join(errors[:40]))
    return data


def stats_for(data: dict) -> dict:
    features = data["features"]
    modules = data["modules"]
    total = len(features)
    plan = [f for f in features if f["plan_scope"]]
    plan_n = len(plan)
    full_score = sum(IMPL_WEIGHT[f["implementation"]] for f in features)
    plan_score = sum(IMPL_WEIGHT[f["implementation"]] for f in plan)
    impl_counts = {k: sum(1 for f in features if f["implementation"] == k) for k in IMPL_ALLOWED}
    sim_counts = {k: sum(1 for f in features if f["simulator"] == k) for k in SIM_ALLOWED}
    dev_counts = {k: sum(1 for f in features if f["device"] == k) for k in DEV_ALLOWED}
    verified = sum(1 for f in features if f["simulator"] == "verified" or f["device"] == "verified")
    deferred = sum(1 for f in features if f["deferred"])
    blocked = sum(1 for f in features if str(f.get("blocker", "")).strip())
    module_rows = []
    for m in modules:
        fs = [f for f in features if f["module"] == m["id"]]
        score = sum(IMPL_WEIGHT[f["implementation"]] for f in fs)
        module_rows.append({
            "id": m["id"],
            "name": m["name"],
            "en": m.get("en", ""),
            "n": len(fs),
            "plan_n": sum(1 for f in fs if f["plan_scope"]),
            "score": score,
            "pct": pct(score, len(fs)),
            "impl": {k: sum(1 for f in fs if f["implementation"] == k) for k in IMPL_ALLOWED},
            "sim": {k: sum(1 for f in fs if f["simulator"] == k) for k in SIM_ALLOWED},
            "sim_verified": sum(1 for f in fs if f["simulator"] == "verified"),
            "sim_partial": sum(1 for f in fs if f["simulator"] == "partial"),
            "sim_unverified": sum(1 for f in fs if f["simulator"] == "unverified"),
            "dev_verified": sum(1 for f in fs if f["device"] == "verified"),
        })
    return {
        "total": total,
        "plan_n": plan_n,
        "deferred": deferred,
        "full_score": full_score,
        "plan_score": plan_score,
        "plan_pct": pct(plan_score, plan_n),
        "full_pct": pct(full_score, total),
        "verify_pct": pct(verified, total),
        "verified": verified,
        "impl": impl_counts,
        "sim": sim_counts,
        "dev": dev_counts,
        "blocked": blocked,
        "modules": module_rows,
    }


def md_cell(value) -> str:
    return str(value).replace("|", "\\|").replace("\r", " ").replace("\n", " ").strip()


def status_for_parity(f: dict) -> str:
    if f["implementation"] == "complete":
        if f["device"] == "verified":
            return "真机验证通过"
        return "模拟器验证通过" if f["simulator"] == "verified" else "已实现未测试"
    if f["implementation"] == "partial":
        return "部分实现"
    return "未实现"


def render_parity(data: dict) -> str:
    out = [
        "# 原版 Android → HarmonyOS 功能对照表",
        "",
        "> **本文件由 `tools/update_progress.py` 根据 `docs/porting_status.json` 自动生成，请勿手工编辑。**",
        "> 状态含义：未实现 / 部分实现 / 已实现未测试 / 模拟器验证通过 / 真机验证通过 / 平台限制 / 外部环境阻塞。",
        "> 实现状态与验证状态分开记账：部分实现即使有局部模拟器验证，仍记为“部分实现”；“已实现未测试”表示代码已完成但缺少端到端证据；“模拟器验证通过”仅代表模拟器，不等同于真机。",
        "> 每个模块对应的原始符号、桥接方法、设置键、Go 方法清单由 `tools/check_parity.py --extract` 提取到 `docs/parity_inventory.json`，请按需读取。",
        f"> 真机测试总览：{device_summary(data)}",
        "> 表字段：唯一功能ID | 所属模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖模块 | 实现状态 | 测试证据 | 优先级 | 已知限制。",
        "",
    ]
    for m in data["modules"]:
        fs = [f for f in data["features"] if f["module"] == m["id"]]
        out += [
            f"## {m['name']}",
            "",
            "| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |",
            "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
        ]
        for f in fs:
            status = status_for_parity(f)
            evidence = str(f["evidence"])
            if status == "模拟器验证通过" and "通过" not in evidence:
                evidence = "通过：" + evidence
            limits = str(f["limits"])
            if str(f.get("blocker", "")).strip():
                limits = f"[阻塞] {f['blocker']}；{limits}"
            if f["deferred"]:
                limits = "⏸️ 主动暂缓（不纳入当前计划进度）。" + limits
            cells = [
                f["id"], m["name"], f["paths_android"], f["paths_harmony"], f["deps"],
                status, evidence, f["priority"], limits,
            ]
            out.append("| " + " | ".join(md_cell(c) for c in cells) + " |")
        out.append("")
    return "\n".join(out).rstrip() + "\n"


def device_summary(data: dict) -> str:
    report = data.get("device_test_summary")
    if not report:
        return "暂无真机测试总览。"
    return f"{report['date']} · {report['source']}：{report['result']}。{report['scope']}"


def render_readme_stats(data: dict, s: dict) -> str:
    def bar(percent: float) -> str:
        # One cell per 5 percentage points. Numbers remain authoritative.
        n = int(percent / 5 + 0.5)
        return "`" + "█" * n + "░" * (20 - n) + "`"

    lines = [
        f"**计划内实现 {fmt_pct(s['plan_pct'])}**　{bar(s['plan_pct'])}",
        "",
        f"已完整实现 **{s['impl']['complete']}** 项，部分实现 **{s['impl']['partial']}** 项，未实现 **{s['impl']['none']}** 项。"
        f"全部 {s['total']} 项中有 {s['deferred']} 项暂缓。",
        "",
        "| 统计范围 | 结果 | 比例 |",
        "| --- | ---: | ---: |",
        f"| 计划内加权实现 | {fmt_score(s['plan_score'])} / {s['plan_n']} | **{fmt_pct(s['plan_pct'])}** |",
        f"| 全部加权实现 | {fmt_score(s['full_score'])} / {s['total']} | {fmt_pct(s['full_pct'])} |",
        f"| 累计完整验证 | {s['verified']} / {s['total']} | {fmt_pct(s['verify_pct'])} |",
        f"| 真机逐项验证 | {s['dev']['verified']} / {s['total']} | {fmt_pct(pct(s['dev']['verified'], s['total']))} |",
        "",
        f"[台账](docs/porting_status.json)更新于 {data['updated']}。完整实现计 1，部分计 0.5，未实现计 0。"
        "验证按历次模拟器或真机完整通过的功能去重，当前版本的回归范围见更新日志。",
        "",
        "<details>",
        "<summary>展开查看各模块的实现与验证情况</summary>",
        "",
        "| 模块 | 完整 | 部分 | 未实现 | 加权实现 | 模拟器通过 |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for m in s["modules"]:
        counts = m["impl"]
        lines.append(f"| {md_cell(m['name'])} | {counts['complete']} | {counts['partial']} | {counts['none']} | "
                     f"{fmt_pct(m['pct'])} | {m['sim_verified']} / {m['n']} |")
    return "\n".join(lines + ["", "</details>"])


def render_compact_svg(data: dict, s: dict) -> str:
    percent = s["plan_pct"]
    return "\n".join([
        '<svg xmlns="http://www.w3.org/2000/svg" width="780" height="144" viewBox="0 0 780 144" role="img" aria-labelledby="title">',
        f'<title id="title">HarmonyOS Porting Progress {fmt_pct(percent)}</title>',
        '<rect width="780" height="144" rx="20" fill="#F0F3FF"/>',
        '<g font-family="Arial, sans-serif">',
        svg_text(30, 39, "HarmonyOS Porting Progress", 20, "#26334D", "600"),
        svg_text(750, 49, fmt_pct(percent), 34, "#4D6BFE", "700", "end"),
        '<rect x="30" y="68" width="720" height="14" rx="7" fill="#DCE3FA"/>',
        f'<rect x="30" y="68" width="{720 * percent / 100:.2f}" height="14" rx="7" fill="#4D6BFE"/>',
        svg_text(30, 113, f"{fmt_score(s['plan_score'])} / {s['plan_n']} weighted features", 16, "#52617D"),
        svg_text(750, 113, f"Updated {data.get('updated', '')}", 15, "#52617D", "400", "end"),
        '</g></svg>',
        "",
    ])


def render_readme_features(data: dict) -> str:
    return "[完整功能清单](docs/FEATURES.md) · [逐项验证与源码对照](docs/PARITY.md)"


def render_full_features(data: dict) -> str:
    out = [
        "# 完整功能适配清单",
        "",
        f"> {device_summary(data)}",
        "",
        f"下表覆盖原版 {len(data['features'])} 项能力，按 {len(data['modules'])} 个模块分组。",
        "“实现”与“模拟器验证 / 真机验证”分开标注；“暂缓”项仍保留在清单中，但不计入计划实现进度。",
        "",
    ]
    for m in data["modules"]:
        fs = [f for f in data["features"] if f["module"] == m["id"]]
        out += [
            f"### {m['name']}（{m['en']}）",
            "",
            "| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |",
            "| --- | --- | --- | --- | --- | --- | --- |",
        ]
        for f in fs:
            impl = f"{IMPL_ICON[f['implementation']]} {IMPL_LABEL[f['implementation']]}"
            if f["deferred"]:
                impl += "（⏸️ 暂缓）"
            note = str(f["limits"])
            if str(f.get("blocker", "")).strip():
                note = f"**阻塞**：{f['blocker']}；{note}"
            cells = [
                f["id"], f["title"], f["original"], impl,
                SIM_LABEL[f["simulator"]], DEV_LABEL[f["device"]], note,
            ]
            out.append("| " + " | ".join(md_cell(c) for c in cells) + " |")
        out.append("")
    out.append("> 每项功能的完整测试证据、原版/鸿蒙源码位置、依赖与优先级见自动生成的 [PARITY.md](PARITY.md)。")
    return "\n".join(out)


def svg_text(x, y, value, size, fill, weight="400", anchor="start", extra="") -> str:
    return (
        f'<text x="{x}" y="{y}" font-size="{size}" fill="{fill}" '
        f'font-weight="{weight}" text-anchor="{anchor}"{extra}>{esc(value)}</text>'
    )


def render_porting_svg(data: dict, s: dict) -> str:
    updated = esc(data.get("updated", ""))
    W, H = 1280, 430
    p = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">',
        '<title id="title">Harmony-link-downloader 移植进度</title>',
        '<desc id="desc">计划实现进度、原版全功能覆盖率与实际验证通过率，数据来自 docs/porting_status.json</desc>',
        '<defs>',
        '<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F8FAFF"/><stop offset="1" stop-color="#EEF3FF"/></linearGradient>',
        '<linearGradient id="primary" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#4D6BFE"/><stop offset="1" stop-color="#7B93FF"/></linearGradient>',
        '<style>text{font-family:"PingFang SC","Hiragino Sans GB","Microsoft YaHei","Noto Sans CJK SC",Arial,sans-serif}</style>',
        '</defs>',
        f'<rect x="0" y="0" width="{W}" height="{H}" rx="28" fill="url(#bg)" stroke="#DCE5FF"/>',
        svg_text(40, 46, "PORTING DASHBOARD · DEEPSEEK BLUE #4D6BFE", 13, "#4D6BFE", "700", extra=' letter-spacing="1.5"'),
        svg_text(40, 84, "Harmony-link-downloader 移植进度", 32, "#0F172A", "700"),
        svg_text(1240, 82, f"唯一数据源：docs/porting_status.json · 更新 {updated}", 13, "#64748B", "400", "end"),
    ]
    cards = [
        {
            "label": "计划实现进度",
            "pct": s["plan_pct"],
            "lines": [
                f"计划内 {s['plan_n']} 项 · 暂缓 {s['deferred']} 项不计",
                f"加权分 {fmt_score(s['plan_score'])} / {s['plan_n']}（完整 1 · 部分 0.5）",
                f"完整 {s['impl']['complete']} · 部分 {s['impl']['partial']} · 未实现 {s['impl']['none']}",
            ],
            "primary": True,
        },
        {
            "label": "原版全功能覆盖率",
            "pct": s["full_pct"],
            "lines": [
                f"全部 {s['total']} 项原版能力清单",
                f"加权分 {fmt_score(s['full_score'])} / {s['total']}（暂缓按实际完成）",
                f"模拟器完整 {s['sim']['verified']} · 部分 {s['sim']['partial']} · 未验证 {s['sim']['unverified']}",
            ],
            "primary": False,
        },
        {
            "label": "实际验证通过率",
            "pct": s["verify_pct"],
            "lines": [
                "仅完整端到端验证计入分子",
                f"模拟器完整 {s['sim']['verified']} / {s['total']}",
                f"真机完整 {s['dev']['verified']} / {s['total']} · 部分验证不计",
            ],
            "primary": False,
        },
    ]
    xs = [40, 460, 880]
    for x, c in zip(xs, cards):
        if c["primary"]:
            fill, stroke, label_color, value_color, sub_color = "#4D6BFE", "#4D6BFE", "#EAF0FF", "#FFFFFF", "#EAF0FF"
            bar_bg = "#FFFFFF"
        else:
            fill, stroke, label_color, value_color, sub_color = "#FFFFFF", "#DCE5FF", "#475569", "#0F172A", "#64748B"
            bar_bg = "#E8EDFF"
        p += [
            f'<rect x="{x}" y="118" width="360" height="236" rx="22" fill="{fill}" stroke="{stroke}"/>',
            svg_text(x + 28, 158, c["label"], 18, label_color, "600"),
            svg_text(x + 28, 232, fmt_pct(c["pct"]), 52, value_color, "700"),
            svg_text(x + 28, 268, c["lines"][0], 13, sub_color),
            svg_text(x + 28, 292, c["lines"][1], 13, sub_color),
            svg_text(x + 28, 316, c["lines"][2], 13, sub_color),
            f'<rect x="{x + 28}" y="330" width="304" height="10" rx="5" fill="{bar_bg}" opacity="{0.28 if c["primary"] else 1}"/>',
        ]
        if c["primary"]:
            p.append(f'<rect x="{x + 28}" y="330" width="304" height="10" rx="5" fill="#FFFFFF" opacity="0.95"/>')
            bar_w = round(304 * c["pct"] / 100, 1)
            p.append(f'<rect x="{x + 28}" y="330" width="{bar_w}" height="10" rx="5" fill="#FFC857"/>')
        else:
            bar_w = round(304 * c["pct"] / 100, 1)
            p.append(f'<rect x="{x + 28}" y="330" width="{bar_w}" height="10" rx="5" fill="url(#primary)"/>')

    legend = [
        ("#22C55E", f"完整实现 {s['impl']['complete']}"),
        ("#F59E0B", f"部分实现 {s['impl']['partial']}"),
        ("#EF4444", f"未实现 {s['impl']['none']}"),
        ("#94A3B8", f"暂缓 {s['deferred']}"),
    ]
    lx = 40
    for color, label in legend:
        p.append(f'<circle cx="{lx + 5}" cy="389" r="5" fill="{color}"/>')
        p.append(svg_text(lx + 18, 394, label, 14, "#334155", "500"))
        lx += 150
    p.append(svg_text(1240, 394, "由 tools/update_progress.py 自动生成，请勿手工编辑", 13, "#64748B", "400", "end"))
    p.append("</svg>")
    return "\n".join(p) + "\n"


def render_module_svg(data: dict, s: dict) -> str:
    rows = s["modules"]
    W = 1280
    top = 124
    row_h = 64
    H = top + row_h * len(rows) + 68
    updated = esc(data.get("updated", ""))
    p = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">',
        '<title id="title">各模块实现与验证进度</title>',
        '<desc id="desc">12 个模块的加权实现进度和模拟器验证数量，数据来自 docs/porting_status.json</desc>',
        '<defs>',
        '<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F8FAFF"/><stop offset="1" stop-color="#EEF3FF"/></linearGradient>',
        '<linearGradient id="modbar" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#4D6BFE"/><stop offset="1" stop-color="#7B93FF"/></linearGradient>',
        '<style>text{font-family:"PingFang SC","Hiragino Sans GB","Microsoft YaHei","Noto Sans CJK SC",Arial,sans-serif}</style>',
        '</defs>',
        f'<rect x="0" y="0" width="{W}" height="{H}" rx="28" fill="url(#bg)" stroke="#DCE5FF"/>',
        svg_text(52, 48, "模块进度 · 实现与验证分开看", 30, "#0F172A", "700"),
        svg_text(52, 78, f"按原版能力清单 {s['total']} 项等权计分；实现权重：完整=1 · 部分=0.5 · 未实现=0；绿=完整验证，黄=部分验证", 13, "#64748B"),
        svg_text(52, 108, f"模块（{len(rows)}）", 12, "#64748B", "600"),
        svg_text(300, 108, "加权实现进度", 12, "#64748B", "600"),
        svg_text(850, 108, "占比", 12, "#64748B", "600"),
        svg_text(942, 108, "实现构成 / 模拟器验证（完整 · 部分 · 未验）", 12, "#64748B", "600"),
    ]
    for i, r in enumerate(rows):
        base = top + i * row_h
        bar_y = base + 3
        bar_w = 540
        fill_w = round(bar_w * r["pct"] / 100, 1)
        p += [
            svg_text(52, base + 21, r["name"], 18, "#0F172A", "600"),
            svg_text(52, base + 40, r["en"], 11, "#94A3B8"),
            f'<rect x="300" y="{bar_y}" width="{bar_w}" height="18" rx="9" fill="#E3EAFF"/>',
        ]
        if fill_w > 0:
            p.append(f'<rect x="300" y="{bar_y}" width="{fill_w}" height="18" rx="9" fill="url(#modbar)"/>')
        p += [
            svg_text(850, base + 22, fmt_pct(r["pct"]), 20, "#4D6BFE", "700"),
            svg_text(942, base + 17, f"实现 {r['impl']['complete']} · 部分 {r['impl']['partial']} · 未实现 {r['impl']['none']}", 13, "#334155", "500"),
            svg_text(942, base + 36, f"模拟器 完整{r['sim_verified']} · 部分{r['sim_partial']} · 未验{r['sim_unverified']}", 12, "#64748B"),
            f'<line x1="52" y1="{base + 54}" x2="1228" y2="{base + 54}" stroke="#E6ECFF"/>',
        ]
    footer_y = top + row_h * len(rows) + 27
    p += [
        svg_text(52, footer_y, f"计划内 {s['plan_n']} 项（不含 {s['deferred']} 项暂缓）· 真实证据分级统计，模拟器通过 ≠ 真机通过", 12, "#64748B"),
        svg_text(1228, footer_y + 20, f"自动生成 · {updated} · docs/porting_status.json", 12, "#64748B", "400", "end"),
        "</svg>",
    ]
    return "\n".join(p) + "\n"


def replace_block(text: str, start: str, end: str, replacement: str) -> str:
    pattern = re.compile(re.escape(start) + r".*?" + re.escape(end), re.S)
    if len(pattern.findall(text)) != 1:
        raise SystemExit(f"README must contain exactly one {start} ... {end} block")
    return pattern.sub(lambda _: f"{start}\n{replacement}\n{end}", text)


def render_readme(data: dict, s: dict) -> str:
    if not README.exists():
        raise SystemExit("README.md is missing; create the template with STATS/FEATURES markers first")
    text = README.read_text(encoding="utf-8")
    text = replace_block(text, "<!-- STATS:START -->", "<!-- STATS:END -->", render_readme_stats(data, s))
    text = replace_block(text, "<!-- FEATURES:START -->", "<!-- FEATURES:END -->", render_readme_features(data))
    return text


def build_outputs(data: dict) -> dict[Path, str]:
    s = stats_for(data)
    return {
        PARITY: render_parity(data),
        FEATURES: render_full_features(data).rstrip() + "\n",
        COMPACT_SVG: render_compact_svg(data, s),
        PORTING_SVG: render_porting_svg(data, s),
        MODULE_SVG: render_module_svg(data, s),
        README: render_readme(data, s),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="只比较生成结果，不写入；不一致时退出 1")
    args = parser.parse_args()
    data = load_data()
    s = stats_for(data)
    outputs = build_outputs(data)
    if args.check:
        stale = []
        for path, expected in outputs.items():
            try:
                actual = path.read_text(encoding="utf-8")
            except FileNotFoundError:
                stale.append(f"{path.relative_to(ROOT)} (missing)")
                continue
            if actual != expected:
                stale.append(str(path.relative_to(ROOT)))
        if stale:
            print("FAILED: generated documentation is stale:")
            for item in stale:
                print("  - " + item)
            print("Run: python3 tools/update_progress.py")
            return 1
        print(f"OK: progress docs up to date ({s['total']} features, {len(outputs)} generated files)")
        return 0
    for path, content in outputs.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    print(
        f"OK: {s['total']} features / {len(s['modules'])} modules; "
        f"plan {fmt_pct(s['plan_pct'])}, full {fmt_pct(s['full_pct'])}, "
        f"verified {fmt_pct(s['verify_pct'])}; wrote {len(outputs)} files"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
