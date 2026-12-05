#!/usr/bin/env python3
"""把 `build/clips/` 里从官方 CAB 直读的 AnimationClip 导入项目动画数据层。

项目既有 schema（`app/data/anim_clips.json` + `app/data/anim/clips/*.json`）与本脚本的关系：

```
app/data/anim/clips/<name>.json
  { name, source, duration, sampleRate, loop,
    curves: [ { attribute, path, classId, keyframes: [ {t, v} ] } ] }

app/data/anim_clips.json            # 每个 clip 一行汇总
  { name, curves, keyframes, duration, loop, sourceFile, sourceHash, frames, maxError }
```

`sourceHash` 取**官方 CAB 内该对象字节的 sha256**（既有条目的 hash 来自原始 `.anim`，
无法在这里复现；用对象字节等价表达"数据来自官方源"）。

用法：
  python3 tool/import_mhy_clips.py --filter TarotBook --dry-run
  python3 tool/import_mhy_clips.py --filter TarotBook
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLIP_SRC = ROOT / "build" / "clips"
CLIP_DST = ROOT / "app" / "data" / "anim" / "clips"
SUMMARY = ROOT / "app" / "data" / "anim_clips.json"
INDEX = ROOT / "app" / "data" / "anim" / "clips" / "_index.json"
INDEX_TOP = ROOT / "app" / "data" / "anim" / "_index.json"

CURVE_FIELDS = ("rotationCurves", "eulerCurves", "positionCurves", "scaleCurves", "floatCurves")


def _is_property(name: str) -> bool:
    """判断字符串是属性名（`m_Alpha`）还是节点层级路径（`Bg/Eff_Input`）。"""
    return bool(name) and (name.startswith("m_") or name.startswith("_")
                           or ("." in name and "/" not in name))


def normalize_curve(curve: dict) -> tuple[str, str]:
    """官方 clip 里两个字符串的先后不稳，按内容判定谁是属性名、谁是节点路径。"""
    first = (curve.get("attribute") or "").strip()
    second = (curve.get("path") or "").strip()
    if _is_property(first):
        return first, second
    if _is_property(second):
        return second, first
    return (first or second), ("second_placeholder" if False else ("" if _is_property(first) else ""))


def build_clip(source_json: dict) -> dict:
    curves = []
    keyframes = 0
    max_t = 0.0
    for field in CURVE_FIELDS:
        for curve in source_json.get(field, []):
            # Unity AnimationCurve 的切线是 Hermite 插值的端点导数（每秒变化量）。
            # 旧转译只保留 t/v，运行时退化成线性插值，丢失缓动——误差可达几十像素。
            # 这里保留有限斜率；inf/NaN 是 Unity 常数曲线的哨兵，归一为 0。
            keys = []
            for k in curve["keys"]:
                row = {"t": round(k["t"], 6), "v": round(k["v"], 6)}
                for src_key, dst_key in (("inSlope", "inSlope"),
                                         ("outSlope", "outSlope")):
                    val = k.get(src_key, 0.0)
                    if isinstance(val, (int, float)) and math.isfinite(val):
                        row[dst_key] = round(val, 6)
                    else:
                        row[dst_key] = 0.0
                keys.append(row)
            keyframes += len(keys)
            if keys:
                max_t = max(max_t, keys[-1]["t"])
            attr, node_path = normalize_curve(curve)
            curves.append({
                "attribute": attr,
                "path": node_path,
                "classId": curve.get("classID", 0),
                "keyframes": keys,
            })
    sample_rate = source_json.get("sampleRate") or 60.0
    duration = max_t if max_t > 0 else round(1.0 / sample_rate, 6)
    # Unity WrapMode: 0=Default 1=Once 2=Loop 4=PingPong 8=ClampForever
    loop = source_json.get("wrapMode") == 2
    name = source_json["name"]
    src = source_json.get("source", {})
    return {
        "name": name,
        "source": f"{src.get('cab', '?')}@0x{src.get('byteStart', 0):x}",
        "duration": round(duration, 6),
        "sampleRate": sample_rate,
        "loop": loop,
        "curves": curves,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--filter", default="TarotBook", help="只导入名字含该子串的 clip")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--force", action="store_true", help="覆盖已存在的 clip 文件")
    ap.add_argument("--reloop", action="store_true",
                    help="只按官方 m_WrapMode 重判已导入 clip 的 loop 标记")
    args = ap.parse_args()

    summary = json.loads(SUMMARY.read_text())
    existing = {row["name"] for row in summary}

    if args.reloop:
        changed = 0
        for row in summary:
            src_path = CLIP_SRC / f"{row['name']}.json"
            if src_path.exists():
                want = json.loads(src_path.read_text()).get("wrapMode") == 2
            else:
                # 无官方同源（项目自制/改名）时按命名约定推断：含 `Loop` 即循环
                want = "Loop" in row["name"]
            if bool(row["loop"]) != want:
                row["loop"] = want
                changed += 1
            clip_path = CLIP_DST / f"{row['name']}.json"
            if clip_path.exists():
                clip = json.loads(clip_path.read_text())
                if bool(clip.get("loop")) != want:
                    clip["loop"] = want
                    clip_path.write_text(json.dumps(clip, ensure_ascii=False, indent=1) + "\n")
        SUMMARY.write_text(json.dumps(summary, ensure_ascii=False, indent=1) + "\n")
        index = json.loads(INDEX.read_text()) if INDEX.exists() else {"clips": 0, "curves": 0, "keyframes": 0, "entries": []}
        index["entries"] = [
            {"name": r["name"], "curves": r["curves"], "keyframes": r["keyframes"],
             "duration": r["duration"], "loop": r["loop"]} for r in summary]
        payload = json.dumps(index, ensure_ascii=False, indent=1) + "\n"
        INDEX.write_text(payload)
        INDEX_TOP.write_text(payload)
        print(f"reloop changed={changed} loopNow={sum(1 for r in summary if r['loop'])}")
        return 0
    index = json.loads(INDEX.read_text()) if INDEX.exists() else {"clips": 0, "curves": 0, "keyframes": 0, "entries": []}

    imported = skipped = 0
    new_rows = []
    for path in sorted(CLIP_SRC.glob("*.json")):
        src = json.loads(path.read_text())
        name = src["name"]
        if args.filter and args.filter not in name:
            continue
        if not src.get("hasTradCurves"):
            skipped += 1
            continue
        if name in existing and not args.force:
            continue
        clip = build_clip(src)
        if not clip["curves"]:
            skipped += 1
            continue
        digest = (src.get("source") or {}).get("sha256", "")

        text = json.dumps(clip, ensure_ascii=False, indent=1) + "\n"
        if not args.dry_run:
            (CLIP_DST / f"{name}.json").write_text(text)
        keyframes = sum(len(c["keyframes"]) for c in clip["curves"])
        new_rows.append({
            "name": name,
            "curves": len(clip["curves"]),
            "keyframes": keyframes,
            "duration": clip["duration"],
            "loop": clip["loop"],
            "sourceFile": f"anim/clips/{name}.json",
            "sourceHash": digest,
            "frames": keyframes,
            "maxError": 0.0,
        })
        imported += 1
        print(f"import {name} curves={len(clip['curves'])} keys={keyframes} dur={clip['duration']}")

    print(f"imported={imported} skipped={skipped} dryRun={args.dry_run}")
    if args.dry_run or not new_rows:
        return 0

    summary.extend(new_rows)
    summary.sort(key=lambda r: r["name"])
    SUMMARY.write_text(json.dumps(summary, ensure_ascii=False, indent=1) + "\n")

    index["clips"] = len(summary)
    index["curves"] = sum(r["curves"] for r in summary)
    index["keyframes"] = sum(r["keyframes"] for r in summary)
    index["entries"] = [
        {"name": r["name"], "curves": r["curves"], "keyframes": r["keyframes"],
         "duration": r["duration"], "loop": r["loop"]} for r in summary
    ]
    payload = json.dumps(index, ensure_ascii=False, indent=1) + "\n"
    INDEX.write_text(payload)
    INDEX_TOP.write_text(payload)
    print(f"summary clips={index['clips']} curves={index['curves']} keyframes={index['keyframes']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
