#!/usr/bin/env python3
"""T-M1-06：把解压后的 CAB 里 `*.prefab` 容器导出为 Dump JSON。

产物：`exports/tarot-dump/<容器路径>.json`，一个 prefab 一个文件。
文件名就是 AssetBundle.m_Container 里的容器路径，所以
「产物里 *.prefab-derived JSON 的容器路径覆盖」可以直接用文件名对账。

只解 hsrext 已解压好的 CAB（`CAB-<hash>` + `.resS`）：这条路径对当前导出集够用。
2026-12-10 修订：旧注释「原始 block 是 Oodle 压缩 + HSR 专有封装，UnityPy/AnimeStudio
都读不了」已推翻。AnimeStudio.CLI（本地编译 `AnimeStudio-src-35036`）可直接读原始
`.block`，4 个目标 prefab 在 `0c3c1fe8...` / `09cae973...` 两个 block，索引命中
41/29/175/199 条，`--types GameObject+MonoBehaviour --group_assets ByContainer`
已实测导出 1429/7157 assets。原始 block 位于
`/Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/StreamingAssets/Asb/Windows/`
（9893 个 / 59 GB）。

解压后的 CAB 是标准 SerializedFile（version 21，target_platform 19 = Switch，小端）。

用法：
  python3 tool/export_prefabs.py --roots /tmp/amp-m1-06 /tmp/tb-extract \
      --out exports/tarot-dump [--filter tarotbook] [--limit N] [--check]

退出码：0 有产物；1 无产物；2 参数/环境错误。
"""
from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import sys
from pathlib import Path

import UnityPy

REPO = Path(__file__).resolve().parent.parent
PPTR_KEYS = ("m_PathID", "path_id")


def iter_cabs(roots: list[Path]):
    for root in roots:
        for dirpath, _dirnames, filenames in os.walk(root):
            for fn in filenames:
                if fn.startswith("CAB-") and not fn.endswith(".resS"):
                    yield Path(dirpath) / fn


def pptr_path_id(node) -> int | None:
    if isinstance(node, dict):
        for k in PPTR_KEYS:
            if k in node:
                return int(node[k])
    return None


def safe_typetree(reader):
    try:
        return reader.read_typetree()
    except Exception:
        return None


def dump_tree(sf, path_id: int, limit_depth: int = 64) -> dict | None:
    reader = sf.objects.get(path_id) or sf.objects.get(str(path_id))
    if reader is None:
        return None
    tt = safe_typetree(reader)
    if tt is None:
        return None
    return {"type": reader.type.name, "pathId": path_id, "tree": tt}


def export_prefab(sf, path_id: int) -> dict | None:
    """导出单个 prefab 文档。

    优先读 GameObject 本体；部分 CAB 的 GameObject typetree 会报
    `Negative length read from TypeTree`（同一批 CAB 里 RectTransform 可读），
    此时回退到「按 m_GameObject 反查 Transform 根」的降级模式，仍然产出层级，
    只是缺 GameObject 名与组件表，文档里用 `fallback: true` 标出。
    """
    go = dump_tree(sf, path_id)
    if go is not None and go["type"] != "GameObject":
        go = None
    go_tt = go["tree"] if go else {}

    comps = []
    for entry in (go_tt.get("m_Component") or []) if go else []:
        pid = pptr_path_id(entry.get("component", entry))
        if pid is None:
            continue
        r = sf.objects.get(pid)
        if r is None:
            continue
        comp = dump_tree(sf, pid)
        comps.append(comp if comp else {"type": r.type.name, "pathId": pid, "tree": None})

    if not comps:
        # 降级：扫本文件全部 Transform/RectTransform，找 m_GameObject 指向该 pathId 的。
        for pid, r in list(sf.objects.items()):
            if r.type.name not in ("Transform", "RectTransform"):
                continue
            tt = safe_typetree(r)
            if not tt:
                continue
            if pptr_path_id(tt.get("m_GameObject")) == path_id:
                comps.append({"type": r.type.name, "pathId": pid, "tree": tt})
                break

    if not comps:
        return None

    # 根 Transform：优先 RectTransform，其次 Transform。
    root_transform = None
    for comp in comps:
        if comp["type"] in ("RectTransform", "Transform"):
            root_transform = comp["pathId"]
            break

    return {
        "container": None,
        "fallback": go is None,
        "gameObject": go,
        "components": comps,
        "hierarchy": collect_children(sf, root_transform, set())
        if root_transform is not None
        else None,
    }


def collect_children(sf, transform_pid: int, seen: set[int], depth: int = 0) -> list[dict]:
    if depth > 64 or transform_pid in seen:
        return []
    seen.add(transform_pid)
    r = sf.objects.get(transform_pid)
    if r is None:
        return []
    tt = safe_typetree(r)
    if tt is None:
        return []
    go_pid = pptr_path_id(tt.get("m_GameObject"))
    node = {
        "transformPathId": transform_pid,
        "gameObjectPathId": go_pid,
        "gameObject": dump_tree(sf, go_pid) if go_pid is not None else None,
        "children": [],
    }
    for child in tt.get("m_Children", []) or []:
        cpid = pptr_path_id(child)
        if cpid is None:
            continue
        node["children"].append(collect_children(sf, cpid, seen, depth + 1))
    return node


def safe_name(path: str) -> Path:
    clean = path.lstrip("/")
    parts = [p for p in clean.split("/") if p not in ("", ".", "..")]
    return Path(*parts)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--roots", nargs="+", required=True, type=Path)
    ap.add_argument("--out", type=Path, default=REPO / "exports" / "tarot-dump")
    ap.add_argument("--filter", default="tarotbook", help="容器路径子串过滤，空串表示不过滤")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--check", action="store_true", help="只统计，不写盘")
    args = ap.parse_args()

    out_dir: Path = args.out
    cabs = sorted(iter_cabs(args.roots))
    if not cabs:
        print(f"NO CAB under {args.roots}", file=sys.stderr)
        return 2

    written: list[str] = []
    seen_containers: set[str] = set()
    read_ok = read_bad = 0
    total_assets = 0

    for cab in cabs:
        if args.limit and len(written) >= args.limit:
            break
        buf = io.StringIO()
        try:
            with contextlib.redirect_stderr(buf):
                env = UnityPy.load(str(cab))
                files = [(n, f) for n, f in env.files.items() if hasattr(f, "objects")]
                for _name, sf in files:
                    for _pid, reader in list(sf.objects.items()):
                        if reader.type.name != "AssetBundle":
                            continue
                        tt = safe_typetree(reader)
                        if not tt:
                            continue
                        for entry in tt.get("m_Container", []) or []:
                            if isinstance(entry, (list, tuple)):
                                container_path, info = entry[0], entry[1]
                            else:
                                container_path, info = entry.get("first"), entry.get("second")
                            if not container_path or not str(container_path).endswith(".prefab"):
                                continue
                            container_path = str(container_path)
                            if args.filter and args.filter not in container_path:
                                continue
                            if container_path in seen_containers:
                                continue
                            asset = info.get("asset") if isinstance(info, dict) else None
                            pid = pptr_path_id(asset) if asset else None
                            if pid is None:
                                continue
                            doc = export_prefab(sf, pid)
                            if doc is None:
                                continue
                            doc["container"] = container_path
                            doc["cab"] = cab.name
                            doc["block"] = cab.parent.parent.name
                            seen_containers.add(container_path)
                            total_assets += 1
                            if not args.check:
                                target = out_dir / safe_name(container_path)
                                target.parent.mkdir(parents=True, exist_ok=True)
                                target.write_text(
                                    json.dumps(doc, ensure_ascii=False, separators=(",", ":")),
                                    encoding="utf-8",
                                )
                            written.append(container_path)
            read_ok += 1
        except Exception:
            read_bad += 1

    if not args.check:
        out_dir.mkdir(parents=True, exist_ok=True)
    print(f"CABS={len(cabs)} read_ok={read_ok} read_bad={read_bad}")
    print(f"FILES={len(written)} PREFABS={len(written)} ASSETS={total_assets}")
    if not args.check:
        print(f"OUT={out_dir}")
    return 0 if written else 1


if __name__ == "__main__":
    sys.exit(main())