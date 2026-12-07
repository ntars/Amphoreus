#!/usr/bin/env python3
"""诊断 289 个未导出 Texture2D 到底卡在哪一步。

`extract_official_assets.py` 的 `img is None` 分支静默 `continue`，不记 err，
于是「未导出」没有原因。本脚本对每个缺失项，遍历它所在 block 的**全部** CAB，
记录：找到对象 / 找到但 typetree 失败 / 找到但 image 为 None / 完全找不到。

输出：build/missing_textures_diag.json
"""
from __future__ import annotations

import glob
import json
import os
import sys

import UnityPy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = "/Users/ntars/Temp/hsr-export-full"
OUT = os.path.join(ROOT, "build", "missing_textures_diag.json")


def main() -> int:
    # 缺失清单必须与 `gen_texture_coverage.py` 同源。原先这里自己扫
    # `build/official_extract/texture2d` 并按精确名比对，漏掉了 `build/mhy_textures`
    # 这一路、也不剥 `_WxH` 后缀，于是把已有贴图判成缺失（例 `10_Nikadory`、`20105`
    # 都在 `mhy_textures` 里），60 条抽样与真实的 286 条差集达 228 行。
    idx = json.load(open(os.path.join(ROOT, "assets/data/asset_index.json")))
    tex = [a for a in idx["assets"] if a["type"] == "Texture2D"]
    cov = json.load(open(os.path.join(ROOT, "app/data/texture_coverage.json")))
    by_name = {}
    for a in tex:
        by_name.setdefault(a["name"], a)
    missing = [by_name[m["name"]] for m in cov["missingList"] if m["name"] in by_name]
    # 采样模式：`byblock` 让每个 block 只取一条。286 个缺失项挤在 36 个 block 上，
    # 按名字排序取前 N 条会全落在少数 block（全是 `10xxxx` 故事图），最大那个
    # `26c347d5…`（42 个）根本进不了样本。要证明「根因是碎片 CAB」，必须每个
    # block 都有代表。
    by_block = any(a == "byblock" for a in sys.argv[1:])
    argv = [a for a in sys.argv[1:] if a != "byblock"]
    limit = int(argv[0]) if argv else len(missing)
    if by_block:
        seen_block: set[str] = set()
        picked = []
        for a in missing:
            b = a.get("block", "")
            if b in seen_block:
                continue
            seen_block.add(b)
            picked.append(a)
        missing = picked
        print(f"[byblock] {len(missing)} 个 block 各取 1 条", flush=True)

    stats: dict[str, int] = {}
    rows = []
    for i, a in enumerate(missing[:limit]):
        blk = a["block"].replace(".block", "")
        dirs = glob.glob(os.path.join(SRC, "*", blk))
        row = {"name": a["name"], "block": blk, "pathId": a["pathId"], "result": None}
        if not dirs:
            row["result"] = "block缺失"
            stats["block缺失"] = stats.get("block缺失", 0) + 1
            rows.append(row)
            continue
        cabs = sorted(glob.glob(os.path.join(dirs[0], "bundle-*/CAB-*")))
        hit = None
        for c in cabs:
            try:
                env = UnityPy.load(c)
            except Exception:
                continue
            for o in env.objects:
                if o.path_id == a["pathId"]:
                    hit = (c, o)
                    break
            if hit:
                break
        if hit is None:
            row["result"] = "全部CAB里都没有此pathId"
            stats[row["result"]] = stats.get(row["result"], 0) + 1
            rows.append(row)
            continue
        c, o = hit
        try:
            dd = o.read_typetree()
        except Exception as exc:
            row["result"] = "typetree失败:" + type(exc).__name__
            stats[row["result"]] = stats.get(row["result"], 0) + 1
            rows.append(row)
            continue
        try:
            data = o.read()
            img = data.image
        except Exception as exc:
            row["result"] = "read失败:" + type(exc).__name__
            stats[row["result"]] = stats.get(row["result"], 0) + 1
            rows.append(row)
            continue
        if img is None:
            sd = dd.get("m_StreamData") or {}
            row["result"] = "image为None"
            row["width"] = dd.get("m_Width")
            row["height"] = dd.get("m_Height")
            row["format"] = dd.get("m_TextureFormat")
            row["streamPath"] = sd.get("path") or ""
            row["streamSize"] = sd.get("size")
            row["cab"] = os.path.basename(c)
            stats["image为None"] = stats.get("image为None", 0) + 1
        else:
            row["result"] = "其实可导出"
            row["size"] = list(img.size)
            stats["其实可导出"] = stats.get("其实可导出", 0) + 1
        rows.append(row)
        if (i + 1) % 20 == 0:
            print(f"{i + 1}/{len(missing[:limit])}", stats, flush=True)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as fh:
        json.dump({"stats": stats, "rows": rows}, fh, ensure_ascii=False, indent=1)
    print(json.dumps(stats, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
