#!/usr/bin/env python3
"""从权威功能清单生成 R4 未完成业务功能分类摘要（不重新审计上游）。"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = json.loads((ROOT / 'docs/porting_status.json').read_text(encoding='utf-8'))

CATEGORIES = {
    '引擎已有能力，仅缺 UI 入口': [
        'MED-002', 'UI-004', 'UI-005', 'UI-008', 'UI-009', 'UI-010', 'UI-011',
        'UI-012', 'UI-013', 'UI-014', 'UI-017', 'VID-012', 'VID-013', 'VID-025',
    ],
    '引擎已有能力，仅缺桥接': [
        'UI-003', 'SYS-004', 'SYS-006', 'SYS-009', 'MED-012', 'PAN-009',
        'VID-003', 'VID-004', 'VID-007', 'VID-010', 'VID-011', 'VID-024', 'VID-016',
    ],
    '需要鸿蒙平台适配': [
        'SYS-013', 'SYS-014', 'SYS-015', 'SYS-016', 'SYS-017', 'SYS-018', 'SYS-020',
        'UI-015', 'UI-016', 'VID-020', 'MED-010',
    ],
    '缺少真实账号验证': [
        'PAN-002', 'PAN-003', 'PAN-007', 'PAN-008', 'PAN-011',
        'VID-019', 'VID-021', 'VID-023', 'VID-027',
    ],
    '上游自身限制/高级能力未移植': [
        'MED-003', 'MED-005', 'MED-006', 'MED-007', 'MED-008', 'MED-009', 'MED-011',
        'SYS-019', 'VID-014', 'VID-015', 'VID-017', 'VID-018',
    ],
    '主动暂缓': ['DL-001', 'DL-002', 'PAN-004', 'PAN-005'],
}

def main():
    features = {f['id']: f for f in DATA['features']}
    incomplete = [f for f in DATA['features'] if f['implementation'] != 'complete' or f['simulator'] != 'verified']
    assigned = {i for ids in CATEGORIES.values() for i in ids}
    ids = {f['id'] for f in incomplete}
    unknown = sorted(assigned - ids)
    missing = sorted(ids - assigned)
    if unknown or missing:
        raise SystemExit(f'分类与清单不一致 unknown={unknown} missing={missing}')
    lines = [
        '# R4 候选功能摘要（自动生成）',
        '',
        f'> 数据源：`docs/porting_status.json`（{len(DATA["features"])} 项）；未完成/未完整验证 {len(incomplete)} 项。',
        '> 生成：`python3 tools/r4_plan.py`。仅用于排期，不改变实现或验证状态。',
        '',
        '| 分类 | 数量 | 功能 ID |',
        '| --- | ---: | --- |',
    ]
    for cat, cids in CATEGORIES.items():
        lines.append(f'| {cat} | {len(cids)} | {", ".join(cids)} |')
    lines += ['', '## 明细', '']
    for cat, cids in CATEGORIES.items():
        lines += [f'### {cat}（{len(cids)}）', '']
        for i in cids:
            f = features[i]
            note = str(f.get('blocker') or f.get('limits') or '').strip().replace('\n', ' ')
            if len(note) > 70:
                note = note[:70] + '…'
            lines.append(f'- {i} {f["title"]}' + (f' — {note}' if note else ''))
        lines.append('')
    (ROOT / 'docs/R4_PLAN.md').write_text('\n'.join(lines).rstrip() + '\n', encoding='utf-8')
    print(f'R4 plan: {len(incomplete)} incomplete features across {len(CATEGORIES)} categories -> docs/R4_PLAN.md')

if __name__ == '__main__':
    main()
