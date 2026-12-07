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
# 两个来源互补：`mhy_textures` 是早期按文件名匹配的一批（2441 个 PNG），
# `official_extract/texture2d` 是后来按 pathId 直接导出的一批（443 个）。
# 单用前者只命中 408，单用后者命中 411，并集 412——后者独有 4 个
# `UI3D_TarotBookBg*`，前者独有 1 个 `Outline2px42R@3x`（`@` 与 `_` 写法差）。
TEX_DIRS = [
    os.path.join(ROOT, 'build', 'mhy_textures'),
    os.path.join(ROOT, 'build', 'official_extract', 'texture2d'),
]
INDEX = os.path.join(ROOT, 'assets', 'data', 'asset_index.json')
OUT = os.path.join(ROOT, 'app', 'data', 'texture_coverage.json')

_SUFFIX = re.compile(r'^(?P<name>.+?)(?:_(?P<w>\d+)x(?P<h>\d+))?\.png$')


def scan_textures() -> dict[str, list[dict]]:
    """名字 → [{file,w,h}]。"""
    out: dict[str, list[dict]] = {}
    for tex_dir in TEX_DIRS:
        if not os.path.isdir(tex_dir):
            continue
        for fn in sorted(os.listdir(tex_dir)):
            if not fn.endswith('.png'):
                continue
            m = _SUFFIX.match(fn)
            if not m:
                continue
            # 不要做 `@`→`_` 归一化：`asset_index` 里 `Outline2px42R@3x` 就是
            # 带 `@` 的原名，改了反而把它从 412 掉到 411。
            name = m.group('name')
            _add(out, name, fn, m)
    return out


def _add(out: dict[str, list[dict]], name: str, fn: str, m: 're.Match[str]') -> None:
    out.setdefault(name, []).append({
        'file': fn,
        'w': int(m.group('w')) if m.group('w') else None,
        'h': int(m.group('h')) if m.group('h') else None,
    })


def main() -> int:
    index = json.load(open(INDEX, encoding='utf-8'))
    t2 = [a for a in index['assets'] if a.get('type') == 'Texture2D']
    tex = scan_textures()

    by_name: dict[str, dict] = {}
    for a in t2:
        by_name.setdefault(a.get('name', ''), a)

    exported: list[dict] = []
    missing: list[dict] = []
    # 字体 SDF 图集（`RPG_CN/CHT/DE/EN/JP/KR_SDF_TarotBook_*Atlas`）在 asset_index 里
    # 也算 Texture2D，但它们不含任何 UI 贴图——项目走 `RPG_CN.ttf` 直接渲染文字。
    # 混进 numerator 会把「UI 贴图覆盖率」抬高 29 个点，属于指标虚高，单列。
    font_atlas: list[dict] = []
    font_atlas_missing: list[dict] = []
    for name, rec in sorted(by_name.items()):
        hits = tex.get(name)
        if 'SDF_TarotBook' in name:
            if not hits:
                font_atlas_missing.append({
                    'name': name,
                    'block': rec.get('block', ''),
                })
            if hits:
                font_atlas.append({
                    'name': name,
                    'files': [h['file'] for h in hits],
                    'sizes': [[h['w'], h['h']] for h in hits],
                })
            continue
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
            'fontAtlas': len(font_atlas),
            'fontAtlasMissing': len(font_atlas_missing),
        },
        'percent': round(num * 100.0 / den, 2) if den else 0.0,
        'exported': exported,
        'missingList': missing,
        'fontAtlasList': font_atlas,
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8') as f:
        json.dump(payload, f, ensure_ascii=False, indent=1)
    print(f"WROTE {OUT} exported={num}/{den} "
          f"({payload['percent']}%) missing={len(missing)}")
    return 0


if __name__ == '__main__':
    sys.exit(main())
