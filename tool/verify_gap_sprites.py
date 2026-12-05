#!/usr/bin/env python3
"""用直接解出的官方 `Texture2D` 像素复核 `assets/data/sprite_parity.json` 里未判定的 sprite。

为什么需要它：185/235 之前靠 UnityPy + `hsr-export-full`（能读的 CAB），
剩下 55 张所在的 CAB 无 type tree。现在 `tool/export_mhy_texture.py` 能直接从 CAB
拿 Texture2D 像素（BC7/DXT5/RGBA32），就能绕开 UnityPy 复核这批。

判定与 `tool/verify_sprite_parity.py` 保持一致：
  identical        逐像素完全相同
  visual_identical 最大通道差 ≤ tol
  mismatch         超过 tol
  texture_missing  该 texture 的 CAB 属「编码类」，像素取不出
  no_project_file  项目里没有这张图

用法：
  python3 tool/verify_gap_sprites.py --tex-dir /tmp/mhytex_all [--tol 2] [--json out.json]
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parent.parent
ASSETS_JSON = ROOT / "app" / "data" / "assets.json"
PARITY_JSON = ROOT / "assets" / "data" / "sprite_parity.json"
SPRITE_DIR = ROOT / "app" / "assets" / "sprites"


def crop_unity_rect(image: Image.Image, rect: list[int]) -> Image.Image:
    """`rect` 是 Unity 的 (x, y, w, h)，原点在**左下**；导出的纹理已翻成 top-down。"""
    x, y, w, h = rect
    top = image.height - (y + h)
    if top < 0 or x < 0 or x + w > image.width or top + h > image.height:
        raise ValueError(f"rect {rect} 越出纹理 {image.width}x{image.height}")
    return image.crop((x, top, x + w, top + h))


def compare(region: Image.Image, project: Image.Image, tol: int) -> tuple[str, int]:
    if region.size != project.size:
        return "size_diff", 0
    a = region.convert("RGBA")
    b = project.convert("RGBA")
    diff = ImageChops.difference(a, b)
    extrema = diff.getextrema()
    worst = max(hi for _, hi in extrema)
    if worst == 0:
        return "identical", 0
    if worst <= tol:
        return "visual_identical", worst
    return "mismatch", worst


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tex-dir", default="/tmp/mhytex_all")
    ap.add_argument("--tol", type=int, default=2)
    ap.add_argument("--json", help="把结果写到这个路径")
    ap.add_argument("--all", action="store_true", help="复核全部 sprite，而不只是未判定的")
    ap.add_argument("--write-parity", help="把本轮结论合并进 sprite_parity.json（verdict 归一为 gate 认得的名字）")
    args = ap.parse_args()

    tex_dir = Path(args.tex_dir)
    assets = json.loads(ASSETS_JSON.read_text())["sprites"]
    parity = json.loads(PARITY_JSON.read_text())["sprites"]

    targets = [name for name, rec in parity.items()
               if args.all or rec.get("verdict") not in ("identical", "visual_identical")]

    cache: dict[str, Image.Image] = {}
    counts: dict[str, int] = {}
    rows = []
    for name in sorted(targets):
        entry = assets.get(name)
        if not entry:
            counts["no_asset_entry"] = counts.get("no_asset_entry", 0) + 1
            rows.append({"sprite": name, "verdict": "no_asset_entry"})
            continue
        texture = entry.get("texture") or name
        rect = entry.get("rect")
        project_file = SPRITE_DIR / Path(entry["file"]).name
        if not project_file.exists():
            counts["no_project_file"] = counts.get("no_project_file", 0) + 1
            rows.append({"sprite": name, "verdict": "no_project_file", "project": str(project_file)})
            continue
        want = tuple(entry.get("textureSize") or ())
        key = f"{texture}@{want}"
        if key not in cache:
            # 同名纹理可能有多个尺寸（`8007` 同时存在 128×128 与 2048×2048），
            # 优先取带尺寸后缀且与 `textureSize` 一致的那份。
            cand = [tex_dir / f"{texture}_{want[0]}x{want[1]}.png"] if len(want) == 2 else []
            cand.append(tex_dir / f"{texture}.png")
            chosen = None
            for path in cand:
                if not path.exists():
                    continue
                img = Image.open(path)
                if not want or tuple(img.size) == want:
                    chosen = img
                    break
                if chosen is None:
                    chosen = img
            cache[key] = chosen
        tex_image = cache[key]
        if tex_image is None:
            counts["texture_missing"] = counts.get("texture_missing", 0) + 1
            rows.append({"sprite": name, "texture": texture, "verdict": "texture_missing"})
            continue
        try:
            region = crop_unity_rect(tex_image, rect or [0, 0, tex_image.width, tex_image.height])
            verdict, worst = compare(region, Image.open(project_file), args.tol)
        except Exception as exc:
            detail = str(exc)
            # 找到的纹理尺寸与 `textureSize` 不符（同名纹理只有小尺寸那份能解出来）
            if "越出纹理" in detail:
                counts["texture_size_mismatch"] = counts.get("texture_size_mismatch", 0) + 1
                rows.append({"sprite": name, "texture": texture,
                             "verdict": "texture_size_mismatch", "detail": detail})
            else:
                counts["error"] = counts.get("error", 0) + 1
                rows.append({"sprite": name, "texture": texture, "verdict": "error", "detail": detail})
            continue
        counts[verdict] = counts.get(verdict, 0) + 1
        rows.append({"sprite": name, "texture": texture, "verdict": verdict, "maxChannelDiff": worst,
                     "region": region.size, "project": tuple(Image.open(project_file).size)})

    for verdict, n in sorted(counts.items()):
        print(f"{verdict}: {n}")
    print(f"checked: {len(targets)}")
    for row in rows:
        if row["verdict"] in ("mismatch", "error", "size_diff"):
            print(f"  {row['verdict']:14} {row['sprite']:44} {row.get('detail') or row.get('maxChannelDiff')}")
    if args.json:
        Path(args.json).write_text(json.dumps(rows, ensure_ascii=False, indent=2))
        print(f"wrote {args.json}")
    if args.write_parity:
        parity_path = Path(args.write_parity)
        doc = json.loads(parity_path.read_text())
        # gate 只认 identical / visual_identical / unresolved / mismatch / size_diff，
        # 具体原因（纹理缺失、尺寸不符）放 detail，不污染计数。
        mapping = {"texture_missing": "unresolved", "texture_size_mismatch": "unresolved", "error": "unresolved"}
        for row in rows:
            rec = doc["sprites"].setdefault(row["sprite"], {})
            rec["verdict"] = mapping.get(row["verdict"], row["verdict"])
            if row.get("detail"):
                rec["detail"] = row["detail"]
            elif "detail" in rec and rec["verdict"] == "unresolved":
                rec.pop("detail", None)
            if row.get("texture"):
                rec["texture"] = row["texture"]
            if row.get("maxChannelDiff") is not None:
                rec["maxChannelDiff"] = row["maxChannelDiff"]
            if row.get("region"):
                rec["region"] = list(row["region"])
            if row.get("project"):
                rec["project"] = list(row["project"])
        counts_out = {k: 0 for k in ("identical", "visual_identical", "unresolved", "mismatch", "size_diff", "project_missing")}
        for rec in doc["sprites"].values():
            v = rec.get("verdict", "?")
            counts_out[v] = counts_out.get(v, 0) + 1
        doc["counts"] = dict(sorted(counts_out.items()))
        parity_path.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n")
        print(f"wrote {parity_path} counts={doc['counts']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
