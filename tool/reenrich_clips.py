#!/usr/bin/env python3
"""reenrich_clips.py —— 给现有 84 个 clip 补齐 Unity 切线（判据 5）。

不新增/删除 clip，只把 `build/clips/<name>.json` 里的 inSlope/outSlope
回填进 `app/data/anim/clips/<name>.json` 的关键帧。这样运行时能用
Hermite 还原 Unity 缓动，而不是线性插值。

源里没有传统曲线（hasTradCurves=false）或已丢失斜率的 clip 跳过。
"""
from __future__ import annotations

import glob
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'build', 'clips')
DST = os.path.join(ROOT, 'app', 'data', 'anim', 'clips')
FIELDS = ('rotationCurves', 'eulerCurves', 'positionCurves', 'scaleCurves', 'floatCurves')


def is_property(name: str) -> bool:
    return bool(name) and (name.startswith('m_') or name.startswith('_')
                           or ('.' in name and '/' not in name))


def norm(curve: dict) -> tuple[str, str]:
    a = (curve.get('attribute') or '').strip()
    b = (curve.get('path') or '').strip()
    if is_property(a):
        return a, b
    if is_property(b):
        return b, a
    return (a or b), ''


def main() -> int:
    enriched = skipped = 0
    total_keys = 0
    for path in sorted(glob.glob(os.path.join(DST, '*.json'))):
        if os.path.basename(path).startswith('_'):
            continue
        name = os.path.basename(path)[:-5]
        sp = os.path.join(SRC, name + '.json')
        if not os.path.exists(sp):
            skipped += 1
            continue
        src = json.load(open(sp, encoding='utf-8'))
        if not src.get('hasTradCurves'):
            skipped += 1
            continue
        proj = json.load(open(path, encoding='utf-8'))
        curves = []
        for field in FIELDS:
            for c in src.get(field, []):
                keys = []
                for k in c.get('keys', []):
                    row = {'t': round(k['t'], 6), 'v': round(k['v'], 6),
                           'inSlope': 0.0, 'outSlope': 0.0}
                    for skey in ('inSlope', 'outSlope'):
                        v = k.get(skey, 0.0)
                        if isinstance(v, (int, float)) and math.isfinite(v):
                            row[skey] = round(v, 6)
                    keys.append(row)
                attr, node = norm(c)
                curves.append({'attribute': attr, 'path': node,
                               'classId': c.get('classID', 0), 'keyframes': keys})
        if not curves:
            skipped += 1
            continue
        # 只替换曲线，保留 duration/sampleRate/loop/source 等既有字段。
        proj['curves'] = curves
        total_keys += sum(len(c['keyframes']) for c in curves)
        with open(path, 'w', encoding='utf-8') as fh:
            json.dump(proj, fh, ensure_ascii=False, indent=1)
            fh.write('\n')
        enriched += 1
    print(f'enriched={enriched} skipped={skipped} keyframes={total_keys}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
