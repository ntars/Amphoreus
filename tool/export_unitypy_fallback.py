#!/usr/bin/env python3
"""用 UnityPy 补导 `export_mhy_texture.py` 漏掉的 Texture2D。

两条导出路径的分工：

- `tool/export_mhy_texture.py` 用**自研** `parse_cab` + `decode_to_rgba`，对完整 CAB
  又快又稳，是主力。
- 有些 CAB 自研解析器读不出、但 UnityPy 能读（例 `RPG_CN_SDF_TarotBook Atlas`
  所在 `d8065ead…` 的 `bundle-0113`），这类只有 2 个，靠本脚本兜底。

输入是 `app/data/texture_coverage.json` 的 `missingList`——与 `gate_coverage` 同源，
不自己再算一遍缺失集合（`tool/diag_missing_textures.py` 曾经自己算，两份清单差 228 行）。

用法：
    python3 tool/export_unitypy_fallback.py            # 全部缺失项都试一遍
    python3 tool/export_unitypy_fallback.py 20         # 只试前 20 个

输出到 `build/mhy_textures/<name>.png`。已存在的文件跳过，可反复跑。
"""
from __future__ import annotations

import glob
import json
import os
import sys

import UnityPy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = "/Users/ntars/Temp/hsr-export-full"
OUT = os.path.join(ROOT, "build", "mhy_textures")
COV = os.path.join(ROOT, "app", "data", "texture_coverage.json")
INDEX = os.path.join(ROOT, "assets", "data", "asset_index.json")


def find_object(block: str, path_id: int):
    """在 block 的全部 CAB 里找 path_id 对应的对象。返回 (cab, obj) 或 None。"""
    dirs = glob.glob(os.path.join(SRC, "*", block))
    if not dirs:
        return None
    for cab in sorted(glob.glob(os.path.join(dirs[0], "bundle-*", "CAB-*"))):
        try:
            env = UnityPy.load(cab)
        except Exception:
            continue
        for obj in env.objects:
            if obj.path_id == path_id:
                return cab, obj
    return None


def main() -> int:
    # `missingList` 只带 `name`/`container`/`block`，没有 `pathId`（那是
    # `export_mhy_texture.py` 与 `asset_index` 才有的字段），这里按名字反查。
    index = json.load(open(INDEX, encoding="utf-8"))
    by_name: dict[str, dict] = {}
    for asset in index["assets"]:
        if asset.get("type") == "Texture2D":
            by_name.setdefault(asset.get("name", ""), asset)
    missing = json.load(open(COV, encoding="utf-8"))["missingList"]
    limit = int(sys.argv[1]) if len(sys.argv) > 1 else len(missing)
    os.makedirs(OUT, exist_ok=True)

    exported = skipped = notfound = unreadable = 0
    for row in missing[:limit]:
        name = row["name"]
        out_path = os.path.join(OUT, f"{name}.png")
        if os.path.exists(out_path):
            skipped += 1
            continue
        asset = by_name.get(name)
        if asset is None or "pathId" not in asset:
            notfound += 1
            print(f"index 里没有 pathId：{name}", flush=True)
            continue
        hit = find_object(asset["block"].replace(".block", ""), asset["pathId"])
        if hit is None:
            notfound += 1
            print(f"未找到 {name}", flush=True)
            continue
        _cab, obj = hit
        try:
            image = obj.read().image
        except Exception as exc:
            unreadable += 1
            print(f"读不出 {name}: {type(exc).__name__}", flush=True)
            continue
        if image is None:
            unreadable += 1
            print(f"image 为 None {name}", flush=True)
            continue
        image.save(out_path)
        exported += 1
        print(f"OK {name} {image.size}", flush=True)

    print(
        f"导出 {exported}，已有跳过 {skipped}，pathId 找不到 {notfound}，读不出 {unreadable}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
