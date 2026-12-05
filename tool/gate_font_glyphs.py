#!/usr/bin/env python3
"""gate_font_glyphs —— 判据 4 / T-M2-04 的字形覆盖机器判定。

判据 4「字体用 RPG_CN.ttf，字形不漂移（±1px 内）」有两层：
  1. 字形覆盖：十态所有 text.content 的字符并集必须在 RPG_CN.ttf 的 cmap 里有字形。
  2. 字形漂移：±1px 逐字叠图——需要渲染器参与，属于 docs/FIDELITY.md 记录的
     已知风险，不在此门禁判定范围内。

本脚本判定第 1 层。旧 `font_verify.dart` 只查文件存在，等于判据 4 没有机器判定；
这里补上真正的覆盖检查。

输出与 Dart 门禁一致的 JSON：{"gate":..., "ok":..., "metrics":..., "detail":...}
退出码：0 全通过 / 1 有缺字形 / 2 环境未就绪。
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TTF = os.path.join(ROOT, 'assets', 'fonts', 'RPG_CN.ttf')
STATES = os.path.join(ROOT, 'assets', 'data', 'states', '*.json')
TEXT_KEYS = ('content', 'raw', 'text')


def collect_chars() -> set[str]:
    chars: set[str] = set()
    for path in sorted(glob.glob(STATES)):
        with open(path, encoding='utf-8') as fh:
            doc = json.load(fh)

        def walk(node):
            if isinstance(node, dict):
                text = node.get('text')
                if isinstance(text, dict):
                    for key in TEXT_KEYS:
                        value = text.get(key)
                        if isinstance(value, str):
                            chars.update(value)
                for value in node.values():
                    walk(value)
            elif isinstance(node, list):
                for value in node:
                    walk(value)

        walk(doc)
    return chars


def cmap_points(path: str) -> set[int]:
    try:
        from fontTools.ttLib import TTFont
    except ImportError:
        raise RuntimeError('缺少 fontTools（pip install fonttools）')

    font = TTFont(path, lazy=True)
    points: set[int] = set()
    for table in font['cmap'].tables:
        points.update(table.cmap.keys())
    return points


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--json', action='store_true')
    args = ap.parse_args()

    if not os.path.isfile(TTF):
        print(json.dumps({'gate': 'gate_font_glyphs', 'ok': False,
                          'metrics': {'error': 'ttf-missing'},
                          'detail': f'缺字体 {TTF}'}, ensure_ascii=False))
        return 2

    chars = collect_chars()
    try:
        points = cmap_points(TTF)
    except Exception as exc:
        print(json.dumps({'gate': 'gate_font_glyphs', 'ok': False,
                          'metrics': {'error': type(exc).__name__},
                          'detail': str(exc)}, ensure_ascii=False))
        return 2

    # 空白/控制字符不占字形，排除。
    needed = {c for c in chars if not c.isspace() and ord(c) >= 0x20}
    missing = sorted(c for c in needed if ord(c) not in points)
    ok = not missing

    metrics = {
        'charsNeeded': len(needed),
        'cmapSize': len(points),
        'missingGlyphs': len(missing),
        'missingChars': ''.join(missing),
    }
    payload = {
        'gate': 'gate_font_glyphs',
        'ok': ok,
        'metrics': metrics,
        'detail': (f'字形覆盖 {len(needed) - len(missing)}/{len(needed)} '
                   f'RPG_CN.ttf cmap={len(points)}')
                  if ok else f'缺字形 {len(missing)}: {"".join(missing)}',
    }
    print(json.dumps(payload, ensure_ascii=False))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
