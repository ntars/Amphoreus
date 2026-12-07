#!/usr/bin/env python3
"""Verify project sprites against the official asset database.

For every sprite referenced by assets/data/states/*.json this resolves the official
record and reports whether the project PNG matches the official pixels.

**出处优先**：贴图名会重名（`8007` 在库里就有 9 条：avatarcutinbg / avatarminiicon /
avataricon …），早先按 `where name=? limit 1` 取第一条会把项目图跟**另一张**官方图比，
于是出现假 `size_diff`，还会去开错误的 CAB 得到假的 `unavailable`。
现在先用 `app/data/assets.json` 里导出时记下的出处（`sourceBlock` + `rect` + texture）
定位记录：`spritePathIds` 反查 pathId，再按 `pathid + source_file` 取 offset。
只有出处缺失时才退回按名字取第一条。

Output: build/sprite_parity.json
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
OUT = os.path.join(PROJ, "build", "sprite_parity.json")
# 可见差异像素数不超过这个值时记 `visual_identical`：官方导出与项目的
# 抗锯齿边缘会差几个像素，这种差异在下游 1920×1080 画布上看不出来。
# 超过它的才是真的「图不一样」。
VISIBLE_TOLERANCE = 64
# 低于这个 alpha 的像素视觉不可见：alpha=1 是 0.4% 不透明度，
# 在 1920×1080 画布上的整体贡献远小于 1/255。
VISIBLE_ALPHA = 8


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


def load_provenance():
    """name -> assets.json 条目（导出时记下的 block/rect/texture）+ 反查 pathId。"""
    path = os.path.join(PROJ, "app/data/assets.json")
    with open(path, encoding="utf-8") as fh:
        doc = json.load(fh)
    sprites = doc.get("sprites") or {}
    ids = doc.get("spritePathIds") or {}
    by_name = {}
    for pid, name in ids.items():
        by_name.setdefault(name, []).append(int(pid))
    prov = {}
    for name, entry in sprites.items():
        if not isinstance(entry, dict):
            continue
        prov[name] = {
            "file": entry.get("file", "").split("/")[-1],
            "rect": entry.get("rect"),
            "block": win_basename(entry.get("sourceBlock", "")).replace(".block", ""),
            "pathIds": by_name.get(name, []),
        }
    return prov


def lookup_record(cur, name: str, prov: dict):
    """优先按出处精确定位；失败才按名字回退。返回 (typ, source, path_id, offset, container)。"""
    p = prov.get(name)
    if p and p["block"] and p["pathIds"]:
        for pid in p["pathIds"]:
            cur.execute(
                "select type, source, pathid, offset, container from assets "
                "where pathid=? and type in ('Sprite','Texture2D') limit 1",
                (pid,),
            )
            row = cur.fetchone()
            if row is not None and win_basename(row[1]).replace(".block", "") == p["block"]:
                return row
        for pid in p["pathIds"]:
            cur.execute(
                "select type, source, pathid, offset, container from assets "
                "where pathid=? and type in ('Sprite','Texture2D') limit 1",
                (pid,),
            )
            row = cur.fetchone()
            if row is not None:
                return row
    cur.execute(
        "select type, source, pathid, offset, container from assets "
        "where name=? and type in ('Sprite','Texture2D') order by type limit 1",
        (name,),
    )
    return cur.fetchone()


def block_dir(block: str):
    for sub in ("ui", "tarot"):
        p = os.path.join(ROOT, sub, block)
        if os.path.isdir(p):
            return p
    return None


_MANIFEST_CACHE: dict = {}


def cab_for(block: str, offset: int):
    md = block_dir(block)
    if md is None:
        return None, "block not split in export"
    if md not in _MANIFEST_CACHE:
        with open(os.path.join(md, "manifest.json"), encoding="utf-8") as fh:
            _MANIFEST_CACHE[md] = json.load(fh)["entries"]
    entries = _MANIFEST_CACHE[md]
    offs = [e["offset"] for e in entries]
    i = bisect.bisect_right(offs, offset) - 1
    if i < 0:
        return None, "offset before first entry"
    e = entries[i]
    cab = os.path.join(md, "bundle-%04d-0x%08x" % (e["index"], e["offset"]), e["cabs"][0])
    if not os.path.exists(cab):
        return None, "cab missing"
    return cab, None


def extract_official(block: str, path_id: int, offset: int):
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
            return None, f"image failed ({type(exc).__name__})"
        return (img, None) if img is not None else (None, "no image data")
    return None, "pathId absent from bundle"


def main() -> int:
    from PIL import Image, ImageChops

    ref = referenced_sprites()
    prov = load_provenance()
    con = sqlite3.connect(DB)
    cur = con.cursor()

    results = []
    counts = {"identical": 0, "visual_identical": 0, "pixel_diff": 0,
              "size_diff": 0, "unavailable": 0, "project_missing": 0}
    for name in sorted(ref):
        file = ref[name]
        row = lookup_record(cur, name, prov)
        rec = {"name": name, "file": file, "official": None, "verdict": None, "detail": None}
        if row is None:
            rec["verdict"] = "unavailable"
            rec["detail"] = "no official record"
            counts["unavailable"] += 1
            results.append(rec)
            continue

        typ, source, path_id, offset, container = row
        block = win_basename(source)
        rec["official"] = {
            "type": typ,
            "block": block,
            "pathId": path_id,
            "offset": offset,
            "container": container,
            "via": "provenance" if (prov.get(name, {}).get("pathIds") and
                                    str(path_id) in {str(x) for x in prov[name]["pathIds"]}) else "name",
        }

        # `file` 来自 `img.file`，形如 `sprites/8007-ef752554.png`，自带
        # `sprites/` 前缀；`app/assets/sprites/` 已经是素材目录，直接拼会得到
        # `app/assets/sprites/sprites/...`，235 个全部误判成 `project_missing`。
        proj_path = os.path.join(PROJ, "app/assets/sprites",
                                 os.path.basename(file))
        if not os.path.exists(proj_path):
            rec["verdict"] = "project_missing"
            rec["detail"] = proj_path
            counts["project_missing"] += 1
            results.append(rec)
            continue

        img, err = extract_official(block.replace(".block", ""), path_id, offset)
        if img is None:
            rec["verdict"] = "unavailable"
            rec["detail"] = err
            counts["unavailable"] += 1
            results.append(rec)
            continue

        pim = Image.open(proj_path).convert("RGBA")
        oim = img.convert("RGBA")
        if pim.size != oim.size:
            rec["verdict"] = "size_diff"
            rec["detail"] = f"official={oim.size} project={pim.size}"
            counts["size_diff"] += 1
        else:
            # 只比**可见像素**。全通道直接 `difference` 会把 alpha==0 区域的
            # RGB 也算进去——官方导出与项目的透明区 RGB 填充不同（预乘与未
            # 预乘、清零与保留原色），实测 11 个 `pixel_diff` 里差异像素
            # 99.0%~99.98% 都在透明区，`UI_Special_1087_TarotBook` 更是
            # 206378 个差异像素里只有 48 个可见。透明区颜色不参与渲染，
            # 比它没有信息量，只会把「视觉一致」记成「像素不同」。
            def _visible(im: Image.Image) -> Image.Image:
                r, g, b, a = im.split()
                zero = Image.new("L", im.size, 0)
                # 阈值必须是 `>= VISIBLE_ALPHA`，不是 `if v`。项目的 sprite 在
                # alpha=1 的像素上保留了 RGB（例如 (53,7,19,1)），而官方导出的
                # 对应像素是 (0,0,0,0)。alpha=1 是 0.4% 不透明度，视觉上完全
                # 不可见，但 `if v` 会把它当可见——实测 6 个 `pixel_diff` 的
                # 差异像素 alpha 全部是 1，一个例外都没有。
                mask = a.point(lambda v: 255 if v >= VISIBLE_ALPHA else 0)
                return Image.merge("RGBA", (
                    Image.composite(r, zero, mask),
                    Image.composite(g, zero, mask),
                    Image.composite(b, zero, mask),
                    a,
                ))

            bbox = ImageChops.difference(_visible(pim), _visible(oim)).getbbox()
            vis = 0
            if bbox is not None:
                d = ImageChops.difference(_visible(pim), _visible(oim))
                vis = sum(1 for px in d.getdata() if px[0] or px[1] or px[2])
            if bbox is None:
                rec["verdict"] = "identical"
                rec["detail"] = f"{oim.size[0]}x{oim.size[1]}"
                counts["identical"] += 1
            elif vis <= VISIBLE_TOLERANCE:
                rec["verdict"] = "visual_identical"
                rec["detail"] = (f"{oim.size[0]}x{oim.size[1]} "
                                 f"visibleDiff={vis} bbox={bbox}")
                counts.setdefault("visual_identical", 0)
                counts["visual_identical"] += 1
            else:
                rec["verdict"] = "pixel_diff"
                rec["detail"] = (f"{oim.size[0]}x{oim.size[1]} "
                                 f"visibleDiff={vis} bbox={bbox}")
                counts["pixel_diff"] += 1
        results.append(rec)

    report = {"total": len(results), "counts": counts, "results": results}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=1)
    print(json.dumps(counts, ensure_ascii=False))
    for r in results:
        if r["verdict"] != "identical":
            print(f"  {r['verdict']:16s} {r['name']:34s} {r['detail']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
