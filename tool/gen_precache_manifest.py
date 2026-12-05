#!/usr/bin/env python3
"""gen_precache_manifest.py —— 生成 PWA 预缓存清单（R-AMP-21 / 判据 10）。

旧 `web/sw.js` 引用的 `textures/` / `raw/` 目录**根本不存在**，且 index.html
从未注册它；Flutter 生成的 `flutter_service_worker.js` 又是自注销的。
结果：PWA 断网能力完全不存在，`gate_pwa` 却只查子串存在并报 PASS。

本脚本从源码确定真实引用闭包，产出 `web/precache-manifest.json`：
  · 十态 JSON 引用的全部 sprite（235 个唯一 key → `assets/sprites/<name>-<hash>.png`）
  · 十态状态 JSON（`assets/assets/data/states/<state>.json`）
  · 字体（`assets/fonts/RPG_CN.ttf` + SDF atlas）
  · spine / anim bindings / clips
  · 固定入口（`/`、`/index.html`、`/manifest.json`、`/favicon.png`）

构建产物（main.dart.js、canvaskit 等）由后续 `--with-build` 从 build/web 补入。

输出含 coverage 统计，供 gate_pwa 判定「清单覆盖引用闭包」。
退出码：0 通过 / 1 失败。
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def norm_key(s: str) -> str:
    """sprite key 规范化：小写、@→-、_→-、去 .tga/.png 扩展名。

    官方命名规则：`Outline2px@3x` → `outline2px-3x`，
    `UI_FrameGlow_03` → `ui-frameglow-03`，
    `UI_Noise_10_Withmask.TGA` → `ui-noise-10-withmask-tga`。
    """
    s = s.lower().replace('@', '-').replace('_', '-')
    # TGA 源在文件名里保留为 `-tga` 后缀（`UI_Noise_10_Withmask.TGA` →
    # `ui-noise-10-withmask-tga-<hash>.png`），不能直接删扩展名。
    s = s.replace('.tga', '-tga')
    for ext in ('.png', '.jpg'):
        if s.endswith(ext):
            s = s[: -len(ext)]
    return s


def sprite_files() -> dict[str, str]:
    """规范化 sprite 名 → 运行时 URL。"""
    out: dict[str, str] = {}
    sprite_dir = os.path.join(ROOT, 'app', 'assets', 'sprites')
    if not os.path.isdir(sprite_dir):
        return out
    for fn in os.listdir(sprite_dir):
        if not fn.endswith('.png'):
            continue
        base = re.sub(r'-[0-9a-f]{8}\.png$', '', fn)
        out[norm_key(base)] = f'assets/sprites/{fn}'
    return out


def state_refs() -> tuple[set[str], set[str]]:
    """从十态 JSON 抽取 sprite 引用 key 与状态 id。"""
    keys: set[str] = set()
    states: set[str] = set()
    for path in glob.glob(os.path.join(ROOT, 'app', 'data', 'states', '*.json')):
        if os.path.basename(path).startswith('_'):
            continue
        data = json.load(open(path, encoding='utf-8'))
        sid = data.get('state') or os.path.splitext(os.path.basename(path))[0]
        states.add(sid)
        for node in data.get('nodes', []):
            img = node.get('img') or {}
            for k in ('sprite', 'texture'):
                v = img.get(k)
                if isinstance(v, str) and v:
                    keys.add(v)
    return keys, states


def node_sprite_files() -> tuple[set[str], int, int]:
    """从节点的 `img.file`（已解析的真实文件名）收集贴图 URL。

    这比从 sprite key 反推可靠：`img.file` 是提取时就写好的实际文件，
    当前十态 1186 个引用节点 100% 命中。返回（URL 集合, 引用数, 缺失数）。
    """
    urls: set[str] = set()
    total = 0
    missing = 0
    for path in glob.glob(os.path.join(ROOT, 'app', 'data', 'states', '*.json')):
        if os.path.basename(path).startswith('_'):
            continue
        data = json.load(open(path, encoding='utf-8'))
        for node in data.get('nodes', []):
            img = node.get('img') or {}
            s = img.get('sprite') or img.get('texture')
            if not s:
                continue
            total += 1
            fp = (img.get('file') or '').strip()
            fp = fp[len('sprites/'):] if fp.startswith('sprites/') else fp
            if not fp:
                missing += 1
                continue
            candidate = os.path.join(ROOT, 'app', 'assets', 'sprites', fp)
            if os.path.exists(candidate):
                urls.add('assets/sprites/' + fp)
            else:
                missing += 1
    return urls, total, missing


def clip_and_binding_urls() -> list[str]:
    urls: list[str] = []
    for path in sorted(glob.glob(os.path.join(ROOT, 'app', 'data', 'anim', 'clips', '*.json'))):
        urls.append('assets/app/data/anim/clips/' + os.path.basename(path))
    for name in ('bindings.json',):
        p = os.path.join(ROOT, 'app', 'data', 'anim', name)
        if os.path.exists(p):
            urls.append('assets/app/data/anim/' + name)
    return urls


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--with-build', action='store_true',
                    help='额外补入 build/web 的代码产物（main.dart.js / canvaskit 等）')
    args = ap.parse_args()

    smap = sprite_files()
    keys, states = state_refs()
    file_urls, node_refs, node_missing = node_sprite_files()

    urls: list[str] = ['/', '/index.html', '/manifest.json', '/favicon.png']
    # 一级：节点 img.file 真实路径（可靠）。
    urls.extend(sorted(file_urls))
    # 二级：sprite key 规范化兜底（补 img.file 未覆盖的 key）。
    missing_keys: list[str] = []
    for key in sorted(keys):
        url = smap.get(norm_key(key))
        if url is None:
            missing_keys.append(key)
            continue
        if url not in urls:
            urls.append(url)

    for sid in sorted(states):
        urls.append(f'assets/assets/data/states/{sid}.json')

    # 字体（RPG_CN.ttf + 可能的 SDF atlas）。
    font_dir = os.path.join(ROOT, 'assets', 'fonts')
    if os.path.isdir(font_dir):
        for fn in sorted(os.listdir(font_dir)):
            if fn.endswith(('.ttf', '.otf', '.png')):
                urls.append(f'assets/fonts/{fn}')

    # spine + anim。
    if os.path.exists(os.path.join(ROOT, 'app', 'data', 'spine.json')):
        urls.append('assets/app/data/spine.json')
    urls.extend(clip_and_binding_urls())

    # about（应用内关于页）。
    if os.path.exists(os.path.join(ROOT, 'app', 'data', 'about.json')):
        urls.append('assets/app/data/about.json')

    build_urls: list[str] = []
    if args.with_build:
        bw = os.path.join(ROOT, 'build', 'web')
        for rel in ('main.dart.js', 'flutter.js', 'flutter_bootstrap.js', 'index.html'):
            if os.path.exists(os.path.join(bw, rel)):
                build_urls.append('/' + rel)
        for dirpath, _dirs, files in os.walk(os.path.join(bw, 'canvaskit')):
            for fn in files:
                rel = os.path.relpath(os.path.join(dirpath, fn), bw)
                build_urls.append('/' + rel.replace(os.sep, '/'))

    # 去重保序。
    seen: set[str] = set()
    deduped: list[str] = []
    for u in urls + build_urls:
        if u in seen:
            continue
        seen.add(u)
        deduped.append(u)

    referenced = len(keys)
    resolved = referenced - len(missing_keys)
    coverage = (resolved / referenced * 100.0) if referenced else 100.0

    manifest = {
        'schema': 1,
        'cacheName': 'amphoreus-precache-v2',
        'generatedBy': 'tool/gen_precache_manifest.py',
        'counts': {
            'referencedSprites': referenced,
            'resolvedSprites': resolved,
            'missingSprites': len(missing_keys),
            'states': len(states),
            'urls': len(deduped),
        },
        'coveragePercent': round(coverage, 2),
        'missingSpriteKeys': missing_keys[:50],
        'urls': deduped,
    }
    out_path = os.path.join(ROOT, 'web', 'precache-manifest.json')
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)

    ok = len(missing_keys) == 0
    if args.json:
        print(json.dumps({'gate': 'gen_precache_manifest', 'ok': ok,
                          'metrics': manifest['counts'],
                          'coveragePercent': manifest['coveragePercent'],
                          'detail': f'WROTE {out_path}'}, ensure_ascii=False))
    else:
        print(f"WROTE {out_path} urls={len(deduped)} coverage={coverage:.2f}% "
              f"missing={len(missing_keys)}")
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
