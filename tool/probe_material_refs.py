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
`global-metadata.dat` 里，而该文件没有随 block 导出。

于是 UnityPy 只能读到 MonoBehaviour 的**基类布局**
（`m_GameObject` / `m_Enabled` / `m_Script` / `m_Name`），
`m_Sprite` 命中率 0，`m_Material` 自然也是 0。

## 用法

    python3 tool/probe_material_refs.py --block-dir ui/6c59002a23493310dec33e10c5181ee6
    python3 tool/probe_material_refs.py --block-dir <dir> --limit 20

退出码：
    0  查到至少一个非空 m_Material（说明环境变了，可以继续提取）
    1  一个都没有（当前现实：缺 IL2CPP 元数据）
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
    ap.add_argument('--block-dir', required=True,
                    help='相对 %s 的 block 目录，如 ui/6c59002a...' % EXPORT_ROOT)
    ap.add_argument('--limit', type=int, default=0, help='只扫前 N 个 CAB')
    args = ap.parse_args()

    try:
        import UnityPy
    except ImportError:
        print('ENV UnityPy 未安装', file=sys.stderr)
        return 2

    root = os.path.join(EXPORT_ROOT, args.block_dir)
    if not os.path.isdir(root):
        print(f'ENV 目录不存在: {root}', file=sys.stderr)
        return 2

    cabs = [c for c in sorted(glob.glob(os.path.join(root, '*', 'CAB-*')))
            if not c.endswith('.resS')]
    if args.limit:
        cabs = cabs[:args.limit]

    mono = sprite = material = 0
    hits = []
    for cab in cabs:
        try:
            env = UnityPy.load(cab)
            objs = list(env.objects)
        except Exception:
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

    print(f'PROBE cabs={len(cabs)} monoBehaviours={mono} '
          f'withSprite={sprite} withMaterial={material}')
    for h in hits:
        print('  HIT', h)

    if not mono:
        print('NOTE 该 block 无 MonoBehaviour（多半是纯素材包）', file=sys.stderr)
        return 1
    if not sprite:
        print('NOTE 读到 MonoBehaviour 但无 m_Sprite 字段 —— '
              '脚本类型定义缺失（IL2CPP global-metadata.dat 不在）', file=sys.stderr)
        return 1
    return 0 if material else 1


if __name__ == '__main__':
    raise SystemExit(main())
