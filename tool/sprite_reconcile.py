#!/usr/bin/env python3
"""Reconcile project sprites against the official asset database.

For every sprite referenced by assets/data/states/*.json this walks *all* official
records (Sprite and Texture2D, any bundle) and classifies the project PNG against the
official pixels using a visible-speed metric:

  identical         - same size, byte identical
  visual_identical  - same size, only invisible differences (alpha==0 RGB, plus
                      premultiply rounding); composite delta over mid-grey <= 2/255
  size_diff         - no official candidate with the project's dimensions
  mismatch          - visible pixels differ; needs review
  unresolved        - no official record could be decoded locally

Writes the durable evidence file assets/data/sprite_parity.json (consumed by
tool/gate_sprites.dart) and the review copies in build/official_fix/.
"""
from __future__ import annotations

import bisect
import glob
import json
import os
import sqlite3
import sys

ROOT = "/Users/ntars/Temp/hsr-export-full"
DB = "/Users/ntars/Temp/hsr-ui-extract-all/hsr_all_assets.sqlite3"
PROJ = "/Users/ntars/Documents/Github/Amphoreus"
DATA_OUT = os.path.join(PROJ, "assets/data/sprite_parity.json")
FIX = os.path.join(PROJ, "build/official_fix")

# Max composite delta (0-255) still considered invisible.
VISIBLE_TOLERANCE = 2.0


def win_basename(p: str) -> str:
    return p.replace("\\", "/").rsplit("/", 1)[-1]


def referenced_sprites():
    ref = {}
    for p in glob.glob(os.path.join(PROJ, "assets/data/states/*.json")):
        with open(p, encoding="utf-8") as fh:
            doc = json.load(fh)

        def walk(n):
            if isinstance(n, dict):
                im = n.get("img")
                if isinstance(im, dict) and im.get("file"):
                    ref.setdefault(im.get("sprite") or im.get("src"), im["file"])
                for v in n.values():
                    walk(v)
            elif isinstance(n, list):
                for v in n:
                    walk(v)

        walk(doc)
    return {k: v for k, v in ref.items() if k}


_MAN: dict = {}


def block_dir(block: str):
    for sub in ("ui", "tarot"):
        p = os.path.join(ROOT, sub, block)
        if os.path.isdir(p):
            return p
    return None


def cab_for(block: str, offset: int):
    md = block_dir(block)
    if md is None:
        return None, "block not split"
    if md not in _MAN:
        with open(os.path.join(md, "manifest.json"), encoding="utf-8") as fh:
            _MAN[md] = json.load(fh)["entries"]
    entries = _MAN[md]
    offs = [e["offset"] for e in entries]
    i = bisect.bisect_right(offs, offset) - 1
    if i < 0:
        return None, "offset < first entry"
    e = entries[i]
    cab = os.path.join(md, "bundle-%04d-0x%08x" % (e["index"], e["offset"]), e["cabs"][0])
    if not os.path.exists(cab):
        return None, "cab missing"
    return cab, None


def try_extract(block: str, path_id: int, offset: int):
    import UnityPy

    cab, err = cab_for(block, offset)
    if cab is None:
        return None, err
    try:
        env = UnityPy.load(cab)
    except Exception as exc:
        return None, f"bundle unreadable ({type(exc).__name__})"
    for obj in env.objects:
        if obj.path_id != path_id:
            continue
        try:
            data = obj.read()
            img = data.image
        except Exception as exc:
            return None, f"object unreadable ({type(exc).__name__})"
        return (img, None) if img is not None else (None, "no pixels")
    return None, "pathId absent"


def load_provenance() -> dict:
    """name -> (block, {pathId})：导出时记下的真实出处（`app/data/assets.json`）。

    同名贴图在库里可能有 9 条（`8007` 就是：avatarcutinbg / avatarminiicon / avataricon …），
    逐条试虽然能兜住，但会先撞上毫不相干的记录、白解析一堆 CAB，还可能挑错。
    所以把出处那一条排到最前面先试。
    """
    path = os.path.join(PROJ, "app/data/assets.json")
    try:
        with open(path, encoding="utf-8") as fh:
            doc = json.load(fh)
    except OSError:
        return {}
    sprites = doc.get("sprites") or {}
    ids = doc.get("spritePathIds") or {}
    by_name: dict = {}
    for pid, name in ids.items():
        by_name.setdefault(name, set()).add(int(pid))
    prov = {}
    for name, entry in sprites.items():
        if not isinstance(entry, dict):
            continue
        block = win_basename(entry.get("sourceBlock", "")).replace(".block", "")
        if block:
            prov[name] = (block, by_name.get(name, set()))
    return prov


def composite_delta(a, b) -> float:
    """Max per-channel delta after compositing both images over the same mid-grey."""
    import numpy as np

    def comp(x):
        al = x[..., 3:4] / 255.0
        return x[..., :3] * al + 128.0 * (1.0 - al)

    return float(np.abs(comp(a) - comp(b)).max())


def main() -> int:
    import numpy as np
    from PIL import Image, ImageChops

    ref = referenced_sprites()
    prov = load_provenance()
    con = sqlite3.connect(DB)
    cur = con.cursor()
    os.makedirs(FIX, exist_ok=True)

    entries = {}
    counts = {"identical": 0, "visual_identical": 0, "size_diff": 0, "mismatch": 0, "unresolved": 0, "project_missing": 0}

    for name in sorted(ref):
        file = ref[name]
        proj_path = os.path.join(PROJ, "app/assets/sprites", file)
        rec = {"file": file}
        cur.execute(
            "select type, source, pathid, offset, container from assets "
            "where name=? and type in ('Sprite','Texture2D')",
            (name,),
        )
        rows = cur.fetchall()
        block, pids = prov.get(name, ("", set()))
        # 出处那条排最前：先按 source_block 命中，再按 pathId 命中，最后才是其它。
        rows.sort(
            key=lambda r: (
                win_basename(r[1]).replace(".block", "") != block,
                r[2] not in pids,
                r[0] != "Sprite",
            )
        )

        if not os.path.exists(proj_path):
            rec.update(verdict="project_missing", detail="file absent")
            counts["project_missing"] += 1
            entries[name] = rec
            continue

        pim = Image.open(proj_path).convert("RGBA")
        pa = np.asarray(pim).astype(np.float64)

        best = None          # (typ, array, size)
        reasons = []
        for typ, source, path_id, offset, _container in rows:
            img, err = try_extract(win_basename(source).replace(".block", ""), path_id, offset)
            if img is None:
                reasons.append(err)
                continue
            oim = img.convert("RGBA")
            if oim.size == pim.size:
                best = (typ, np.asarray(oim).astype(np.float64), oim.size, source, path_id)
                if ImageChops.difference(pim, oim).getbbox() is None:
                    break
            elif best is None:
                best = (typ, np.asarray(oim).astype(np.float64), oim.size, source, path_id)

        if best is None:
            rec.update(verdict="unresolved", detail="; ".join(sorted(set(reasons))[:2]) or "no record")
            counts["unresolved"] += 1
            entries[name] = rec
            continue

        typ, oa, size, source, path_id = best
        rec["source"] = {
            "type": typ,
            "block": win_basename(source).replace(".block", ""),
            "pathId": path_id,
        }
        if size != pim.size:
            rec.update(verdict="size_diff", detail=f"official={size[0]}x{size[1]} project={pim.size[0]}x{pim.size[1]}")
            counts["size_diff"] += 1
            entries[name] = rec
            continue

        exact = np.array_equal(pa, oa)
        delta = 0.0 if exact else composite_delta(pa, oa)
        if exact:
            rec.update(verdict="identical", delta=0.0, detail=f"{size[0]}x{size[1]}")
            counts["identical"] += 1
        elif delta <= VISIBLE_TOLERANCE:
            rec.update(verdict="visual_identical", delta=round(delta, 3), detail=f"{size[0]}x{size[1]}")
            counts["visual_identical"] += 1
            Image.fromarray(oa.astype(np.uint8), "RGBA").save(os.path.join(FIX, file))
        else:
            rec.update(verdict="mismatch", delta=round(delta, 3), detail=f"{size[0]}x{size[1]}")
            counts["mismatch"] += 1
            Image.fromarray(oa.astype(np.uint8), "RGBA").save(os.path.join(FIX, file))
        entries[name] = rec

    doc = {
        "schema": "amphoreus/sprite-parity@1",
        "generatedFrom": "hsr_all_assets.sqlite3 + hsr-export-full (UnityPy)",
        "tolerance": VISIBLE_TOLERANCE,
        "total": len(entries),
        "counts": counts,
        "sprites": entries,
    }
    with open(DATA_OUT, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=0, sort_keys=True)
    print(json.dumps(counts, ensure_ascii=False))
    for name, rec in entries.items():
        if rec["verdict"] in ("mismatch", "size_diff", "project_missing"):
            print(f"  {rec['verdict']:16s} {name:34s} {rec.get('detail')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
