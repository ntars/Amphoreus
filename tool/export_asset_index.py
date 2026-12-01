#!/usr/bin/env python3
"""T-M1-07：把 hsr_all_assets.sqlite3 的 tarotbook 子集导出为 assets/data/asset_index.json。

只导 container 含 /tarotbook/ 的行，不搬 5G 全表。验收口径见开发手册 T-M1-07：
产物条数必须等于 sqlite 中同一 WHERE 条件的 count(*)，不一致即失败。

用法：
  python3 tool/export_asset_index.py --sqlite /path/hsr_all_assets.sqlite3
  python3 tool/export_asset_index.py --sqlite ... --check   # 只比对不写盘
退出码：0 一致；1 条数或字段不一致；2 环境缺失。
"""
from __future__ import annotations

import argparse
import json
import sqlite3
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "assets" / "data" / "asset_index.json"
WHERE = "container_l LIKE '%tarotbook%'"
COLUMNS = ("id", "name", "container", "type", "source_file", "pathid", "hash", "offset")


def read_rows(sqlite_path: Path) -> list[dict]:
    con = sqlite3.connect(f"file:{sqlite_path}?mode=ro", uri=True)
    try:
        cur = con.execute(
            f"SELECT {', '.join(COLUMNS)} FROM assets WHERE {WHERE} ORDER BY container, type, name"
        )
        rows = []
        for row in cur:
            rows.append(
                {
                    "id": row[0],
                    "name": row[1],
                    "container": row[2],
                    "type": row[3],
                    "block": row[4],
                    "pathId": row[5],
                    "hash": row[6],
                    "offset": row[7],
                }
            )
        return rows
    finally:
        con.close()


def build(rows: list[dict]) -> dict:
    by_type: dict[str, int] = {}
    for r in rows:
        by_type[r["type"]] = by_type.get(r["type"], 0) + 1
    return {
        "schema": 1,
        "generatedFrom": "hsr_all_assets.sqlite3",
        "where": WHERE,
        "total": len(rows),
        "byType": dict(sorted(by_type.items(), key=lambda kv: (-kv[1], kv[0]))),
        "assets": rows,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sqlite", required=True, help="hsr_all_assets.sqlite3 路径")
    ap.add_argument("--check", action="store_true", help="只比对，不写盘")
    args = ap.parse_args()

    sqlite_path = Path(args.sqlite)
    if not sqlite_path.is_file():
        print(f"MISSING sqlite={sqlite_path}", file=sys.stderr)
        return 2

    rows = read_rows(sqlite_path)
    doc = build(rows)
    text = json.dumps(doc, ensure_ascii=False, separators=(",", ":"))

    if args.check:
        if not OUT.is_file():
            print(f"MISSING {OUT.relative_to(REPO)}")
            return 1
        have = json.loads(OUT.read_text(encoding="utf-8"))
        ok = have.get("total") == doc["total"] and have.get("assets") == doc["assets"]
        print(
            f"{'OK' if ok else 'MISMATCH'} expect={doc['total']} "
            f"actual={have.get('total')} assetsEqual={have.get('assets') == doc['assets']}"
        )
        return 0 if ok else 1

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text + "\n", encoding="utf-8")
    print(f"EXPORT {OUT.relative_to(REPO)} total={doc['total']} bytes={len(text)}")
    print("BY_TYPE " + " ".join(f"{k}={v}" for k, v in doc["byType"].items()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
