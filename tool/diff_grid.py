#!/usr/bin/env python3
"""把 `render_official_ref.py --compare` 的像素差按网格聚合，指出差在哪。

`compare()` 只给一个总数（`diff=N`）和一个 `worst`，不说明位置；
`diff = Image.new("RGB", a.size)` 那行是死代码，既没写像素也没保存。
本脚本按 GRID_X × GRID_Y 分块统计差异像素数，输出前 N 块及其坐标，
用来判断是「某块整图缺失/错位」还是「全图均匀偏差」。

用法：python3 tool/diff_grid.py [state]
"""
from __future__ import annotations

import sys
from pathlib import Path

import json

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
REF = ROOT / "build" / "official_ref"
PROBE = ROOT / "build" / "render_probe"
GRID_X, GRID_Y = 16, 9
TOL = 8  # 与 render_official_ref.py 的 `--tol` 默认值一致；用 2 会多算 2.6 倍


def text_boxes(state: str) -> list[list[int]]:
    """优先用 `render_state` 实际记录的框，保证与 `compare()` 的跳过集合完全一致。"""
    try:
        import importlib.util

        spec = importlib.util.spec_from_file_location(
            "ror", str(ROOT / "tool" / "render_official_ref.py")
        )
        ror = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ror)  # type: ignore[union-attr]
        tmp = ROOT / "build" / "_diffgrid_tmp.png"
        st = ror.render_state(state, tmp)
        boxes = st.get("textBoxes") or []
        tmp.unlink(missing_ok=True)
        if boxes:
            # 返回 (用于跳过判定的外扩框, 用于算分母的原始框)。
            # `compare()` 里 `skipped = sum(b[2]*b[3] for b in skip)` 用的是
            # **未外扩**的原始框，分母不能把外扩的 4px 也算进去。
            return ([[b[0] - 4, b[1] - 4, b[2] + 8, b[3] + 8] for b in boxes],
                    [list(b) for b in boxes])
    except Exception as exc:
        print(f"  （render_state 不可用，退回 json：{type(exc).__name__}）")
    raw = _json_text_boxes(state)
    return ([[b[0] - 4, b[1] - 4, b[2] + 8, b[3] + 8] for b in raw], raw)


def _json_text_boxes(state: str) -> list[list[int]]:
    path = ROOT / "assets" / "data" / "states" / f"{state}.json"
    if not path.exists():
        return []
    raw = json.load(open(path, encoding="utf-8"))
    nodes = raw.get("nodes") if isinstance(raw, dict) else raw
    out: list[list[int]] = []
    for n in nodes or []:
        if not isinstance(n, dict):
            continue
        # 节点没有 `type` 字段：带 `text` 对象的就是文本节点，矩形在 `abs`
        if not n.get("text"):
            continue
        r = n.get("abs") or n.get("box")
        if isinstance(r, dict) and r.get("w") and r.get("h"):
            out.append([int(r["l"]), int(r["t"]), int(r["w"]), int(r["h"])])
    # 与 compare() 一致：外扩 4px
    return [[b[0] - 4, b[1] - 4, b[2] + 8, b[3] + 8] for b in out]


def analyze(state: str) -> None:
    a = Image.open(REF / f"{state}.png").convert("RGB")
    b = Image.open(PROBE / f"{state}.png").convert("RGB")
    if a.size != b.size:
        print(f"{state}: 尺寸不同 {a.size} vs {b.size}")
        return
    w, h = a.size
    cw, ch = w / GRID_X, h / GRID_Y
    pa, pb = a.load(), b.load()
    cells = [[0] * GRID_X for _ in range(GRID_Y)]
    total = 0
    boxes, raw_boxes = text_boxes(state)
    for y in range(h):
        gy = min(GRID_Y - 1, int(y / ch))
        row = cells[gy]
        in_row = [b for b in boxes if b[1] <= y < b[1] + b[3]]
        for x in range(w):
            if any(b[0] <= x < b[0] + b[2] for b in in_row):
                continue
            ca, cb = pa[x, y], pb[x, y]
            if max(abs(ca[0] - cb[0]), abs(ca[1] - cb[1]), abs(ca[2] - cb[2])) > TOL:
                row[min(GRID_X - 1, int(x / cw))] += 1
                total += 1
    skipped = sum(b[2] * b[3] for b in raw_boxes)
    compared = max(1, w * h - skipped)
    print(f"{state}: {w}x{h} 差异 {total} px / 比较 {compared} px"
          f"（{100.0 * total / compared:.2f}%，跳过 {len(boxes)} 个文本框）")
    flat = sorted(
        ((cells[gy][gx], gx, gy) for gy in range(GRID_Y) for gx in range(GRID_X)),
        reverse=True,
    )
    print(f"  每格 {cw:.0f}x{ch:.0f}，前 10 块：")
    for cnt, gx, gy in flat[:10]:
        if cnt == 0:
            break
        x0, y0 = int(gx * cw), int(gy * ch)
        print(f"    格({gx:2d},{gy}) 区域[{x0:4d},{y0:4d},{int((gx+1)*cw):4d},"
              f"{int((gy+1)*ch):4d}] 差异 {cnt:6d} px "
              f"({100.0 * cnt / (cw * ch):5.1f}%)")
    nonzero = sum(1 for r in cells for c in r if c)
    print(f"  有差异的格：{nonzero}/{GRID_X * GRID_Y}")


def main() -> int:
    states = sys.argv[1:] or ["reward"]
    for s in states:
        analyze(s)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
