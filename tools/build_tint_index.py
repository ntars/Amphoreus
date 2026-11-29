#!/usr/bin/env python3
"""构建期产物：判定每张 UI 贴图的顶点色可用哪种 CSS 手段还原。

Unity UI Image 的顶点色是与贴图逐像素相乘：
  · 灰度贴图（R≈G≈B，含纯白）：乘法结果 = 「alpha/灰度当形状，color 当颜色」，
    CSS 可以精确还原 —— mask-image + background-color。
  · 彩色贴图：乘法会改变色相，mask 会丢纹理，只能用逐像素运算；
    image.js 走 canvas multiply（运行时染色并缓存），构建期不需要产物。

输出 app/data/tint.json: { "<file>.png": "mask" | "color" }
"""
import json, os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sprites = os.path.join(ROOT, 'app', 'assets', 'sprites')
out = {}
files = sorted(f for f in os.listdir(sprites) if f.endswith('.png'))
for f in files:
    im = Image.open(os.path.join(sprites, f)).convert('RGBA')
    gray = True
    for r, g, b, a in im.get_flattened_data() if hasattr(im, 'get_flattened_data') else im.getdata():
        if a > 8 and (max(r, g, b) - min(r, g, b)) > 12:
            gray = False
            break
    out[f] = 'mask' if gray else 'color'
dest = os.path.join(ROOT, 'app', 'data', 'tint.json')
with open(dest, 'w', encoding='utf-8') as fh:
    json.dump(out, fh, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
    fh.write('\n')
nmask = sum(1 for v in out.values() if v == 'mask')
print(f'tint index: mask={nmask} color={len(out)-nmask} total={len(out)} -> {dest}')
