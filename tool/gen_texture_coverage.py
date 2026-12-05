#!/usr/bin/env python3
"""gen_texture_coverage.py —— Texture2D 导出覆盖率（判据 13 / M2 收官）。

`gate_coverage` 原先把 `texturePct` **硬编码为 0.0**（注释「尚未单独导出」），
但 `build/mhy_textures/` 实际已有一批从官方 CAB 导出的 Texture2D PNG。
本脚本扫描该目录，与 `assets/data/asset_index.json` 的 704 个 Texture2D 对照，
产出可复现的真实分子/差集，供 gate_coverage 判定。

匹配规则：
  · 文件名去掉 `_WxH` 尺寸后缀得到名字；同名多尺寸保留多条
  · 名字（大小写敏感）与 asset_index 的 `name` 精确匹配计入导出
  · 其余记为差集（含来源 block 与是否加密 CAE）

输出：app/data/texture_coverage.json
退出码：0
"""
from __future__ import annotations

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX_DIR = os.path.join(ROOT, 'build', 'mhy_textures')
INDEX = os.path.join(ROOT, 'assets', 'data', 'asset_index.json')
OUT = os.path.join(ROOT, 'app', 'data', 'texture_coverage.json')

_SUFFIX = re.compile(r'^(?P<name>.+?)(?:_(?P<w>\d+)x(?P<h>\d+))?\.png$')


def scan_textures() -> dict[str, list[dict]]:
    """名字 → [{file,w,h}]。"""
    out: dict[str, list[dict]] = {}
    if not os.path.isdir(TEX_DIR):
        return out
    for fn in sorted(os.listdir(TEX_DIR)):
        if not fn.endswith('.png'):
            continue
        m = _SUFFIX.match(fn)
        if not m:
            continue
        name = m.group('name')
        out.setdefault(name, []).append({
            'file': fn,
            'w': int(m.group('w')) if m.group('w') else None,
            'h': int(m.group('h')) if m.group('h') else None,
        })
    return out


def main() -> int:
    index = json.load(open(INDEX, encoding='utf-8'))
    t2 = [a for a in index['assets'] if a.get('type') == 'Texture2D']
    tex = scan_textures()

    by_name: dict[str, dict] = {}
    for a in t2:
        by_name.setdefault(a.get('name', ''), a)

    exported: list[dict] = []
    missing: list[dict] = []
    for name, rec in sorted(by_name.items()):
        hits = tex.get(name)
        if hits:
            exported.append({
                'name': name,
                'files': [h['file'] for h in hits],
                'container': rec.get('container', ''),
                'sizes': [[h['w'], h['h']] for h in hits],
            })
        else:
            missing.append({
                'name': name,
                'container': rec.get('container', ''),
                'block': rec.get('block', ''),
            })

    den = len(by_name)
    num = len(exported)
    payload = {
        'schema': 1,
        'generatedBy': 'tool/gen_texture_coverage.py',
        'sourceDir': 'build/mhy_textures',
        'counts': {
            'denominator': den,
            'numerator': num,
            'missing': len(missing),
        },
        'percent': round(num * 100.0 / den, 2) if den else 0.0,
        'exported': exported,
        'missingList': missing,
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(payload, f, ensure_ascii=False, indent=1)
    print(f"WROTE {OUT} exported={num}/{den} "
          f"({payload['percent']}%) missing={len(missing)}")
    return 0


if __name__ == '__main__':
    sys.exit(main())
