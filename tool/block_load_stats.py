#!/usr/bin/env python3
"""逐 block 统计 CAB 加载成功率，把 243 个 UI 贴图缺口分成两类。

上一轮定位到根因是「部分 CAB 元数据损坏」（`read_str out of bounds`），但只有 3 个
block 有实测数。这脚本跑满全部 block，产出两类口径：

- `loadFail`：CAB 加载失败数。这些 CAB 里装了什么看不到，是「可能补回」的部分。
- `pidNotInOk`：目标 pathId 在**所有能加载的 CAB** 里都找不到。这说明对象要么在失败的
  CAB 里，要么本地这批 CAB 跟 `asset_index`（来自 sqlite）压根不是同一版本。

两者处置不同：前者需要完整 bundle 重新导出，后者说明索引与本地素材错版。

输出 `build/block_load_stats.json`。
"""
from __future__ import annotations

import glob
import json
import os
import sys
from collections import Counter

import UnityPy

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = "/Users/ntars/Temp/hsr-export-full"
COV = os.path.join(ROOT, "app", "data", "texture_coverage.json")
INDEX = os.path.join(ROOT, "assets", "data", "asset_index.json")
OUT = os.path.join(ROOT, "build", "block_load_stats.json")


def main() -> int:
    cov = json.load(open(COV, encoding="utf-8"))
    index = json.load(open(INDEX, encoding="utf-8"))

    by_name: dict[str, dict] = {}
    for asset in index["assets"]:
        if asset.get("type") == "Texture2D":
            by_name.setdefault(asset.get("name", ""), asset)

    # block → 该 block 的缺失项
    per_block: dict[str, list[dict]] = {}
    for row in cov["missingList"]:
        block = (by_name.get(row["name"]) or {}).get("block", "").replace(".block", "")
        if not block:
            continue
        per_block.setdefault(block, []).append(
            {"name": row["name"], "pathId": (by_name.get(row["name"]) or {}).get("pathId")}
        )

    only = sys.argv[1] if len(sys.argv) > 1 else None
    rows = []
    for block, wanted in sorted(per_block.items(), key=lambda kv: -len(kv[1])):
        if only and block != only:
            continue
        dirs = glob.glob(os.path.join(SRC, "*", block))
        if not dirs:
            rows.append({"block": block, "missing": len(wanted), "error": "block缺失"})
            continue
        root = os.path.basename(os.path.dirname(dirs[0]))
        cabs = sorted(
            c for c in glob.glob(os.path.join(dirs[0], "bundle-*", "CAB-*"))
            if not c.endswith(".resS")
        )
        ok = fail = 0
        pids: set[int] = set()
        errs: Counter[str] = Counter()
        for cab in cabs:
            try:
                env = UnityPy.load(cab)
            except Exception as exc:
                fail += 1
                errs[str(exc)[:34]] += 1
                continue
            ok += 1
            for obj in env.objects:
                pids.add(obj.path_id)
        found = [w["name"] for w in wanted if w["pathId"] in pids]
        not_in_ok = [w["name"] for w in wanted if w["pathId"] not in pids]
        rows.append({
            "block": block,
            "root": root,
            "missing": len(wanted),
            "cabs": len(cabs),
            "loadOk": ok,
            "loadFail": fail,
            "failPct": round(fail * 100.0 / len(cabs), 1) if cabs else 0.0,
            "pidInOkCabs": len(found),
            "pidNotInOk": len(not_in_ok),
            "topErrors": dict(errs.most_common(3)),
        })
        print(
            f"{block[:8]} 缺{len(wanted):3d} CAB{len(cabs):4d} 成功{ok:4d} 失败{fail:4d}"
            f" ({rows[-1]['failPct']:5.1f}%) 在可读CAB里{len(found):3d} 不在{len(not_in_ok):3d}",
            flush=True,
        )

    payload = {
        "schema": 1,
        "generatedBy": "tool/block_load_stats.py",
        "blocks": len(rows),
        "totalMissing": sum(r.get("missing", 0) for r in rows),
        "totalCabs": sum(r.get("cabs", 0) for r in rows),
        "totalLoadOk": sum(r.get("loadOk", 0) for r in rows),
        "totalLoadFail": sum(r.get("loadFail", 0) for r in rows),
        "totalPidInOk": sum(r.get("pidInOkCabs", 0) for r in rows),
        "rows": rows,
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=1)
    print(
        f"WROTE {OUT} blocks={payload['blocks']} 缺={payload['totalMissing']} "
        f"CAB={payload['totalCabs']} 成功={payload['totalLoadOk']} "
        f"失败={payload['totalLoadFail']} 可读CAB里找到={payload['totalPidInOk']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
