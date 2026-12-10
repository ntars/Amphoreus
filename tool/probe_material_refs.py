#!/usr/bin/env python3
"""probe_material_refs.py —— 探查 Image 组件的 `m_Material` 能否读出。

## 这个脚本存在的原因

`app/data/states/*.json` 里每个 `img.material` 都是空字符串，而
`attic/legacy-2026-11/tools/import_unitypy_dump.py:174` 写着 `"material": ""`
——**硬编码**，从没试图读过 `m_Material`。所以「节点该用哪个材质」这层
关联从来没进过数据。

本脚本回答一个问题：现在还能不能把它读出来。

## 结论（2026-12-05 实测）

**不能。** Unity 的 UI `Image` 是 `MonoBehaviour`（classID 114），
它的字段（`m_Material` / `m_Sprite` / `m_Type` …）属于**脚本自定义字段**，
需要脚本类型定义才能解析。HSR 是 IL2CPP，这些定义在
`global-metadata.dat` 里。2026-12-10 修订：该文件**已找到**（见下），
旧结论「没有随 block 导出 / 全盘不存在」已推翻；剩余缺口是把 metadata 转成
UnityPy 可读 typetree/dummy DLL 的步骤，不是文件本身。

于是 UnityPy 只能读到 MonoBehaviour 的**基类布局**
（`m_GameObject` / `m_Enabled` / `m_Script` / `m_Name`），
`m_Sprite` 命中率 0，`m_Material` 自然也是 0。

## 用法

    python3 tool/probe_material_refs.py --block-dir ui/6c59002a23493310dec33e10c5181ee6
    python3 tool/probe_material_refs.py --block-dir <dir> --limit 20

退出码：
    0  查到至少一个非空 m_Material（说明环境变了，可以继续提取）
    1  一个都没有（当前现实：IL2CPP 元数据尚未转成 typetree/dummy；global-metadata.dat 已找到）
    2  环境未就绪（UnityPy 缺失或目录不存在）
"""
from __future__ import annotations

import argparse
import glob
import os
import sys

EXPORT_ROOT = '/Users/ntars/Temp/hsr-export-full'


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--block-dir',
                    help='相对 %s 的 block 目录，如 ui/6c59002a...；'
                         '不给则自动扫描（见 --scan）' % EXPORT_ROOT)
    ap.add_argument('--scan', type=int, default=40,
                    help='未给 --block-dir 时，自动扫前 N 个 block，找出第一个'
                         '含 MonoBehaviour 的（默认 40）。这条模式存在的理由：'
                         '手动给的 hash 往往是纯素材包，monoBehaviours=0，白跑一趟。')
    ap.add_argument('--limit', type=int, default=0, help='只扫前 N 个 CAB')
    args = ap.parse_args()

    try:
        import UnityPy
    except ImportError:
        print('ENV UnityPy 未安装', file=sys.stderr)
        return 2

    def probe_block(rel: str, limit: int):
        root = os.path.join(EXPORT_ROOT, rel)
        if not os.path.isdir(root):
            return None
        cabs = [c for c in sorted(glob.glob(os.path.join(root, '*', 'CAB-*')))
                if not c.endswith('.resS')]
        if limit:
            cabs = cabs[:limit]
        mono = sprite = material = 0
        hits = []
        broken = 0
        for cab in cabs:
            try:
                env = UnityPy.load(cab)
                objs = list(env.objects)
            except Exception:
                broken += 1
                continue
            for o in objs:
                if o.type.name != 'MonoBehaviour':
                    continue
                try:
                    d = o.read(check_read=False)
                except Exception:
                    continue
                mono += 1
                sp = getattr(d, 'm_Sprite', None)
                if sp is None:
                    continue
                sprite += 1
                mm = getattr(d, 'm_Material', None)
                pid = getattr(mm, 'm_PathID', None) if mm is not None else None
                if pid:
                    material += 1
                    if len(hits) < 10:
                        hits.append((os.path.relpath(cab, root), pid))
        return (len(cabs), mono, sprite, material, hits, broken)

    if args.block_dir:
        targets = [args.block_dir]
    else:
        ui_dir = os.path.join(EXPORT_ROOT, 'ui')
        if not os.path.isdir(ui_dir):
            print(f'ENV 目录不存在: {ui_dir}', file=sys.stderr)
            return 2
        # 只取目录：`os.listdir` 会带上 `.DS_Store`，直接拼进去会撞
        # 「ENV 目录不存在」然后整趟白跑（第一次就踩了）。
        names = sorted(d for d in os.listdir(ui_dir)
                       if os.path.isdir(os.path.join(ui_dir, d)))
        targets = [os.path.join('ui', d) for d in names[:args.scan]]
        print(f'AUTO 扫描 {len(targets)} 个 block 找含 MonoBehaviour 的')

    chosen = None
    for rel in targets:
        r = probe_block(rel, args.limit)
        if r is None:
            print(f'ENV 目录不存在: {rel}', file=sys.stderr)
            return 2
        cabs, mono, sprite, material, hits, broken = r
        if mono == 0 and not args.block_dir:
            print(f'  skip {rel.split("/")[-1][:12]} cabs={cabs} mono=0'
                  + (f' 解析失败={broken}' if broken else ''))
            continue
        chosen = (rel, r)
        break

    if chosen is None:
        print(f'AUTO 扫完 {len(targets)} 个 block，一个含 MonoBehaviour 的都没有')
        return 1

    rel, (cabs, mono, sprite, material, hits, broken) = chosen
    if not args.block_dir:
        print(f'AUTO 命中 {rel}')
    print(f'PROBE block={rel} cabs={cabs} monoBehaviours={mono} '
          f'withSprite={sprite} withMaterial={material}'
          + (f' 解析失败={broken}' if broken else ''))
    for h in hits:
        print('  HIT', h)

    if not mono:
        print('NOTE 该 block 无 MonoBehaviour（多半是纯素材包）', file=sys.stderr)
        return 1
    if not sprite:
        print('NOTE 读到 MonoBehaviour 但无 m_Sprite 字段 —— '
              '脚本类型定义缺失（IL2CPP 元数据未转 typetree/dummy；global-metadata.dat 已找到）', file=sys.stderr)
        return 1
    return 0 if material else 1


if __name__ == '__main__':
    raise SystemExit(main())
