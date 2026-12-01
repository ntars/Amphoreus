#!/usr/bin/env python3
"""T-M1-08：导出九泰坦（01_Ianos … 09_Moneta）的贴图名与配色到 assets/data/titans.json。

数据来源（全部为实测，不编造）：
- 贴图名 / 容器 / block / pathId：`hsr_all_assets.sqlite3` 的
  `container_l LIKE '%tarotbooktitanicon%' AND type='Texture2D'`。
- RogueTitanType 枚举值：`attic/legacy-2026-11/out/il2cpp/dump.cs` 的
  `public enum RogueTitanType : System.Enum`。
- 配色：`attic/legacy-2026-11/dump/bookletCover.json` 里 Image 组件的 `color`。

**配色只有 1/9 能落地，这是已知阻塞，不是遗漏**：
九张 Texture2D 实测是白色单色蒙版（`01_Ianos` 72×72 RGBA32，平均 `#fefefe`、alpha 74），
本身不含配色；配色只存在于 UI Image 的 `m_Color`。而目标 prefab 的 CAB
`enable_type_tree=0`、无 MonoScript 定义，MonoBehaviour 读不出 typetree，
`exports/tarot-dump/` 的 285 个 MonoBehaviour 中仅 25 个有 tree、0 个含 `m_Color`。
因此 `color` 为 null 的条目一律写 `colorResolved: false`，不填猜测值。

用法：
  python3 tool/export_titans.py --sqlite PATH [--check]
退出码：0 九条齐全；1 条数/字段不符；2 环境缺失。
"""
from __future__ import annotations

import argparse
import json
import sqlite3
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "assets" / "data" / "titans.json"
LEGACY_COVER = REPO / "attic" / "legacy-2026-11" / "dump" / "bookletCover.json"

# 手册 T-M1-08 指定的九条：01_Ianos … 09_Moneta（sqlite 里另有 10–12，不在本卡范围）
NINE = [
    ("01", "Ianos"),
    ("02", "Talentum"),
    ("03", "Olonyx"),
    ("04", "Georia"),
    ("05", "Phageina"),
    ("06", "Aigle"),
    ("07", "Kephale"),
    ("08", "Cerces"),
    ("09", "Moneta"),
]

# RPG.GameCore.RogueTitanType，取自 out/il2cpp/dump.cs:266378 起的枚举
ROGUE_TITAN_TYPE = {
    "Moneta": 120,
    "Ianos": 121,
    "Phageina": 122,
    "Zagreus": 123,
    "Nikadory": 124,
    "Xenatos": 125,
    "Aigle": 126,
    "Cerces": 127,
    "Kephale": 128,
    "Olonyx": 129,
    "Talentum": 130,
}


def query_textures(sqlite_path: Path) -> dict[str, dict]:
    con = sqlite3.connect(f"file:{sqlite_path}?mode=ro", uri=True)
    try:
        rows = con.execute(
            "SELECT name, container, source_file, pathid, hash, offset FROM assets "
            "WHERE container_l LIKE '%tarotbooktitanicon%' AND type='Texture2D' "
            "ORDER BY container"
        ).fetchall()
    finally:
        con.close()
    out: dict[str, dict] = {}
    for name, container, block, pathid, hash_, offset in rows:
        out[name] = {
            "name": name,
            "container": container,
            "block": block,
            "pathId": pathid,
            "hash": hash_,
            "offset": offset,
        }
    return out


def legacy_colors() -> dict[str, dict]:
    """从 legacy bookletCover 抽 sprite -> color（只有 01_Ianos 能命中）。"""
    if not LEGACY_COVER.is_file():
        return {}
    doc = json.loads(LEGACY_COVER.read_text(encoding="utf-8"))
    found: dict[str, dict] = {}

    def walk(node):
        if isinstance(node, dict):
            for comp in node.get("components") or []:
                if isinstance(comp, dict) and comp.get("type") == "Image":
                    sprite = comp.get("sprite") or ""
                    rgba = comp.get("color")
                    if sprite and isinstance(rgba, list) and len(rgba) == 4:
                        found.setdefault(
                            sprite,
                            {
                                "rgba": rgba,
                                "sprite": sprite,
                                "texture": comp.get("texture"),
                                "node": node.get("path") or node.get("id"),
                            },
                        )
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(doc)
    return found


def to_hex(rgba: list[float]) -> str:
    r, g, b = (max(0, min(255, round(c * 255))) for c in rgba[:3])
    return f"#{r:02x}{g:02x}{b:02x}"


def build(textures: dict[str, dict], colors: dict[str, dict]) -> dict:
    titans = []
    for no, ident in NINE:
        key = f"{no}_{ident}"
        tex = textures.get(key)
        if tex is None:
            raise SystemExit(f"sqlite 缺少 {key} 的 Texture2D 记录")
        sprite = f"{no}_{ident}"
        color = colors.get(sprite)
        entry = {
            "no": no,
            "id": ident,
            "sprite": sprite,
            "texture": tex["name"],
            "container": tex["container"],
            "block": tex["block"],
            "pathId": tex["pathId"],
            "hash": tex["hash"],
            "offset": tex["offset"],
            "rogueTitanType": ROGUE_TITAN_TYPE.get(ident),
            "colorResolved": color is not None,
            "color": None
            if color is None
            else {
                "hex": to_hex(color["rgba"]),
                "rgba": color["rgba"],
                "source": "attic/legacy-2026-11/dump/bookletCover.json",
                "node": color["node"],
            },
        }
        titans.append(entry)
    return {
        "schema": 1,
        "generatedFrom": [
            "hsr_all_assets.sqlite3 (tarotbooktitanicon Texture2D)",
            "attic/legacy-2026-11/out/il2cpp/dump.cs (RogueTitanType)",
            "attic/legacy-2026-11/dump/bookletCover.json (Image.color)",
        ],
        "total": len(titans),
        "colorResolved": sum(1 for t in titans if t["colorResolved"]),
        "colorBlocker": (
            "九张 Texture2D 是白色单色蒙版（01_Ianos 72x72 RGBA32 平均 #fefefe alpha 74），"
            "配色只在 UI Image.m_Color；目标 CAB enable_type_tree=0 且无 MonoScript 定义，"
            "MonoBehaviour 读不出 typetree，285 个导出组件里 0 个含 m_Color"
        ),
        "titans": titans,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sqlite", required=True)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    sqlite_path = Path(args.sqlite)
    if not sqlite_path.is_file():
        print(f"MISSING sqlite={sqlite_path}", file=sys.stderr)
        return 2

    doc = build(query_textures(sqlite_path), legacy_colors())
    text = json.dumps(doc, ensure_ascii=False, indent=1)

    if args.check:
        if not OUT.is_file():
            print(f"MISSING {OUT.relative_to(REPO)}")
            return 1
        have = json.loads(OUT.read_text(encoding="utf-8"))
        ok = have.get("titans") == doc["titans"] and have.get("total") == doc["total"]
        print(
            f"{'OK' if ok else 'MISMATCH'} total={doc['total']} "
            f"colorResolved={doc['colorResolved']} equal={have.get('titans') == doc['titans']}"
        )
        return 0 if ok else 1

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text + "\n", encoding="utf-8")
    print(f"EXPORT {OUT.relative_to(REPO)} total={doc['total']} colorResolved={doc['colorResolved']}")
    for t in doc["titans"]:
        print(f"  {t['sprite']:<14} {t['block'][:8]} color={t['color']['hex'] if t['color'] else 'unresolved'}")
    return 0 if doc["total"] == 9 else 1


if __name__ == "__main__":
    sys.exit(main())