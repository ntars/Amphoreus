#!/usr/bin/env python3
"""render_official_ref —— 用官方 state 数据 + 官方贴图**独立**合成一张参考图。

这是「与官方一模一样」的第二个实现：`assets/data/states/<state>.json` 是官方 UI 树
（节点盒、alpha、层级、九宫格、tint、文本），`sprites/` 是按官方 PNG 逐像素复核过的
贴图。本脚本不读 Flutter 的任何产物，只按节点数据画一张 1920×1080 的 PNG，
再与项目实际渲染（`build/render_probe/<state>.png`）逐像素比对。

两者一致 = 强证据；不一致 = 精确到像素的差异清单。

    python3 tool/render_official_ref.py                    # 渲染全部 10 态
    python3 tool/render_official_ref.py --state=entrance   # 只渲一态
    python3 tool/render_official_ref.py --compare          # 渲染后与项目产物对比

退出码：0 全部一致（或未开启 --compare）/ 1 存在差异 / 2 环境未就绪。
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SPRITES = ROOT / "sprites"
STATES = ROOT / "assets" / "data" / "states"
PROBE = ROOT / "build" / "render_probe"
OUT = ROOT / "build" / "official_ref"
FONTS = ROOT / "fonts"

CANVAS = (1920, 1080)


def _hex_color(value: str, fallback: tuple[int, int, int] = (255, 255, 255)) -> tuple[int, int, int]:
    if not isinstance(value, str) or not value.startswith("#") or len(value) < 7:
        return fallback
    try:
        return (int(value[1:3], 16), int(value[3:5], 16), int(value[5:7], 16))
    except ValueError:
        return fallback


def _nine_patch(src: Image.Image, size: tuple[int, int], border: list[float]) -> Image.Image:
    """九宫格拉伸：四角不缩放，四边单向拉伸，中心双向拉伸。"""
    tw, th = int(round(size[0])), int(round(size[1]))
    if tw <= 0 or th <= 0:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0))
    l, b, r, t = (int(round(v)) for v in (list(border) + [0, 0, 0, 0])[:4])
    sw, sh = src.size
    # border 超出源图时按比例压回，避免负宽度
    l = max(0, min(l, sw)); r = max(0, min(r, sw - l))
    b = max(0, min(b, sh)); t = max(0, min(t, sh - b))
    if l + r >= tw:
        l = r = 0
    if b + t >= th:
        b = t = 0
    out = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    xs_src = [0, l, sw - r, sw]
    xs_dst = [0, l, tw - r, tw]
    ys_src = [0, t, sh - b, sh]
    ys_dst = [0, t, th - b, th]
    for i in range(3):
        for j in range(3):
            sx0, sx1 = xs_src[j], xs_src[j + 1]
            sy0, sy1 = ys_src[i], ys_src[i + 1]
            dx0, dx1 = xs_dst[j], xs_dst[j + 1]
            dy0, dy1 = ys_dst[i], ys_dst[i + 1]
            if sx1 <= sx0 or sy1 <= sy0 or dx1 <= dx0 or dy1 <= dy0:
                continue
            piece = src.crop((sx0, sy0, sx1, sy1))
            target = (dx1 - dx0, dy1 - dy0)
            if piece.size != target:
                piece = piece.resize(target, RESAMPLE)
            # **不能**把 `piece` 同时当 mask：`paste(im, box, mask)` 会用 mask 的
            # alpha 做 `out = piece*piece_a + out*(1-piece_a)`，而 `out` 初始全透明，
            # 结果 alpha 变成 `piece_a^2`。九宫格边框贴图的 alpha 本来就在 0.5 附近，
            # 平方后掉到 0.25——`talk` 的 `x=130` 处源 alpha 137 被算成 75，
            # 整条边框比参考暗一半。九宫格九块互不重叠，直接覆盖即可。
            out.paste(piece, (dx0, dy0))
    return out


def _tile(src: Image.Image, size: tuple[int, int]) -> Image.Image:
    tw, th = int(round(size[0])), int(round(size[1]))
    if tw <= 0 or th <= 0:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0))
    out = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    sw, sh = src.size
    if sw == 0 or sh == 0:
        return out
    for y in range(0, th, sh):
        for x in range(0, tw, sw):
            out.paste(src, (x, y))
    return out


def _fit_aspect(src: Image.Image, size: tuple[int, int]) -> Image.Image:
    tw, th = int(round(size[0])), int(round(size[1]))
    if tw <= 0 or th <= 0:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0))
    sw, sh = src.size
    if sw == 0 or sh == 0:
        return Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    # Unity UGUI `Image.type = Simple` 默认拉伸填满，只有 `m_PreserveAspect = 1`
    # 才保持宽高比。**导出数据里确实带着这个标记**：节点的 `img.aspect` 为 `"keep"`
    # 就是 `preserveAspect` 为真。原来这里注释写「导出数据里没有该标记」并按
    # stretch 处理，与 Dart 侧的等比居中实现正好相反——
    # `entrance` 的 `TarotBookIcon`（85×101 塞进 44×44 框）：Dart 等比得宽 37，
    # 这里拉伸得宽 44，实测两侧跨度 35 vs 41，`x=74` 整条竖带对不上。
    scale = min(tw / sw, th / sh)
    dw, dh = max(1, round(sw * scale)), max(1, round(sh * scale))
    out = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    out.alpha_composite(src.resize((dw, dh), RESAMPLE), (round((tw - dw) / 2), round((th - dh) / 2)))
    return out


def _apply_tint(layer: Image.Image, img: dict, node_alpha: float) -> Image.Image:
    """`tint == "mask"` 用贴图 alpha 当遮罩填 `color`；`color` 则 RGB 相乘。"""
    r, g, b = _hex_color(img.get("color") or "#ffffff")
    color_alpha = float(img.get("colorAlpha") or 0.0) * float(node_alpha)
    if color_alpha <= 0:
        return Image.new("RGBA", layer.size, (0, 0, 0, 0))
    alpha = layer.getchannel("A")
    if img.get("tint") == "mask":
        rgb = Image.new("RGB", layer.size, (r, g, b))
    else:
        rgb = Image.merge("RGB", [
            layer.getchannel("R").point(lambda v: v * r // 255),
            layer.getchannel("G").point(lambda v: v * g // 255),
            layer.getchannel("B").point(lambda v: v * b // 255),
        ])
    alpha = alpha.point(lambda v: int(v * color_alpha))
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    return out


RESAMPLE = Image.BILINEAR
NO_CLIP = False

_IMG_CACHE: dict[str, Image.Image | None] = {}


def _load_sprite(name: str) -> Image.Image | None:
    """按 `img.file` 加载贴图。

    `img.file` 是**运行时资源路径**（`sprites/xxx.png`），而 `SPRITES` 已经
    指向 `assets/sprites/`。早先的 `assets/data/states/` 副本里 `file` 是裸
    文件名（`xxx.png`），直接 `SPRITES / name` 恰好能命中；两者一混就出错：

    * 拿裸名配 `SPRITES` → 命中；
    * 拿 `sprites/xxx.png` 配 `SPRITES` → `assets/sprites/sprites/xxx.png`，
      全部 miss。

    实测踩过：重新生成 `assets/data/states/` 之后 `drawn` 从 53 掉到 0，
    `wikiDialog` 匹配率从 99.1% 崩到 **8.39%**。所以这里统一取 basename，
    两种数据格式都能加载。
    """
    base = name.rsplit("/", 1)[-1] if "/" in name else name
    if base in _IMG_CACHE:
        return _IMG_CACHE[base]
    path = SPRITES / base
    img = Image.open(path).convert("RGBA") if path.exists() else None
    _IMG_CACHE[base] = img
    return img


_FONT_CACHE: dict[int, ImageFont.FreeTypeFont] = {}


def _font(size: int) -> ImageFont.FreeTypeFont:
    size = max(4, size)
    if size not in _FONT_CACHE:
        _FONT_CACHE[size] = ImageFont.truetype(str(FONTS / "RPG_CN.ttf"), size)
    return _FONT_CACHE[size]


def _anchor_for(align: str) -> str:
    align = (align or "lowerLeft").lower()
    # PIL anchor：第二字符必须是 t/m/a/s/b/d 之一（t=顶、m=中线、a=基线上沿）
    vertical = "t" if align.startswith("upper") else ("m" if align.startswith("middle") else "a")
    horizontal = "l" if align.endswith("left") else ("m" if align.endswith("center") else "r")
    return horizontal + vertical  # PIL 的 anchor 是「水平+垂直」，如 "la"


def render_state(state: str, out_path: Path) -> dict:
    doc = json.loads((STATES / f"{state}.json").read_text())
    nodes = doc["nodes"]
    canvas_w, canvas_h = CANVAS
    # 底色取项目 `Stage` 的 `ColoredBox` 值（`lib/stage/stage.dart` 的 0xFF11111A）。
    # 官方数据里 `canvas` 段只带 renderMode/scaleFactor/refW/refH，没有 Camera 的
    # clearColor；两边用同一个底色，才能把比对差异收敛到「画了什么」而不是「底是什么」。
    base = Image.new("RGBA", (canvas_w, canvas_h), (0x11, 0x11, 0x1A, 255))
    stats = {"state": state, "nodes": len(nodes), "drawn": 0, "text": 0,
             "skippedInactive": 0, "missingSprite": 0, "skippedAlpha": 0}

    active = [n for n in nodes if n.get("active")]
    stats["skippedInactive"] = len(nodes) - len(active)
    # 只按官方 DFS 遍历序。`layer` 是 `GameObject.layer`（相机剔除位掩码），
    # 与绘制顺序无关；把它当第一键会让整块不透明背景盖到前景边框上。
    active.sort(key=lambda n: n.get("order", 0))

    # mask 节点（Image+Mask / RectMask2D）本身不画：它的图只用于定义裁剪区，
    # 直接画出来就是屏幕上那片突兀的白板。子孙绘制时裁剪到它的矩形。
    by_id = {n.get("id"): n for n in nodes}

    def mask_clips(node: dict) -> list[list[float]]:
        clips: list[list[float]] = []
        cur = node
        seen = set()
        while cur is not None:
            pid = cur.get("parent")
            if not pid or pid in seen:
                break
            seen.add(pid)
            cur = by_id.get(pid)
            if cur is None:
                break
            if cur.get("mask") and cur.get("active"):
                box = cur.get("abs") or {}
                clips.append([box.get("l", 0), box.get("t", 0), box.get("w", 0), box.get("h", 0)])
        return clips

    def clip_to(layer: Image.Image, xy: tuple[int, int], clips: list[list[float]]) -> Image.Image | None:
        """把 layer 裁到 mask 矩形交集上（坐标都换算到 layer 本地像素）。"""
        if not clips or NO_CLIP:
            return layer
        x0, y0 = xy
        left, top = 0, 0
        right, bottom = layer.size
        for cl, ct, cw, ch in clips:
            left = max(left, int(round(cl - x0)))
            top = max(top, int(round(ct - y0)))
            right = min(right, int(round(cl + cw - x0)))
            bottom = min(bottom, int(round(ct + ch - y0)))
        if right <= left or bottom <= top:
            return None
        # 用 alpha 蒙版裁剪，**不要** crop 再 paste 回同尺寸图：
        # `paste` 的坐标一旦和 `alpha_composite` 的偏移不一致，整层就会位移
        # （实测 `mail`/`star`/`bookletPage` 因而整体下移 6~8px，
        #  `--no-clip` 时 dy 立刻归 0）。同尺寸 copy + 蒙版乘法没有任何坐标参与。
        mask = Image.new("L", layer.size, 0)
        ImageDraw.Draw(mask).rectangle([left, top, right - 1, bottom - 1], fill=255)
        out = layer.copy()
        out.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
        return out

    for node in active:
        alpha = float(node.get("alpha") or 0.0)
        if alpha <= 0.002:
            stats["skippedAlpha"] += 1
            continue
        box = node.get("abs") or {}
        w, h = int(round(box.get("w", 0))), int(round(box.get("h", 0)))
        x, y = int(round(box.get("l", 0))), int(round(box.get("t", 0)))
        if w <= 0 or h <= 0:
            continue

        img = node.get("img")
        # `RectMask2D`（`mask == "rect"`）是**组件**，挂在有 Image 的 GameObject 上时
        # 图像照常渲染，只额外裁剪子节点。原来一律 `img = None`，把这类节点整个吞掉：
        # `reward` 的 `order 142`（`#161d34` 0.8 的暗蓝底条，348×43）因此从未绘制，
        # 实测把它涂成纯红后参考图**一个红像素都没有**，`drawn` 45 也纹丝不动。
        # 只有 `Image + Mask`（`mask == "sprite"`）才是「图只用来定义裁剪区」。
        if node.get("mask") == "sprite":
            img = None
        if img:
            if not img.get("resolved"):
                # Unity `Image` 没有 sprite 时 `mainTexture` 回退到 `s_WhiteTexture`
                # （4×4 纯白），画的是 `Graphic.color` 着色矩形，**不是不画**。
                # 只有 `src/sprite/file` 全空才属于这种「真的没有 sprite」；
                # 有引用却解析失败才记 missingSprite。
                # 注意用 falsy 而不是 `is None`：两份数据对「空」的表示不同——
                # `app/data/states/` 用 JSON null，`assets/data/states/` 用空字符串。
                # 第一版写 `is None`，在 legacy 数据上一个都没匹配上（solidRect=0），
                # 补丁看着「跑了」，其实十个态一个像素没动。
                _nosprite = not (img.get("src") or img.get("sprite")
                                 or img.get("file"))
                if _nosprite and (img.get("colorAlpha") or 0) > 0.004:
                    # 直接合成，**不设 layer 就指望后面统一 paste**——
                    # 第一版这么写，`layer` 只在 `else` 分支里被 paste，
                    # 于是补丁跑完十个态一个像素没变（`wikiDialog` 仍 18268）。
                    _c = _hex_color(img.get("color") or "#ffffff")
                    _a = (img.get("colorAlpha") or 0) * (node.get("alpha") or 1)
                    _layer = Image.new(
                        "RGBA", (max(1, int(w)), max(1, int(h))),
                        (_c[0], _c[1], _c[2], int(255 * max(0, min(1, _a)))))
                    _layer = clip_to(_layer, (x, y), mask_clips(node))
                    if _layer is not None:
                        base.alpha_composite(_layer, (x, y))
                        stats["solidRect"] = stats.get("solidRect", 0) + 1
                        stats["drawn"] += 1
                else:
                    stats["missingSprite"] += 1
            else:
                src = _load_sprite(img.get("file") or "")
                if src is None:
                    stats["missingSprite"] += 1
                elif (img.get("tint") == "mask" and max(src.size) <= 8
                      and w * h > 0.5 * canvas_w * canvas_h):
                    # `whitebg` 是 4×4 纯白占位贴图。当它被铺满半屏以上时，官方是
                    # 用 UI 材质 + 顶点色渲染成渐变遮罩，静态数据里没有那层渐变，
                    # 照搬就是一块不透明白板。小面积（输入框、分割线）仍照常绘制。
                    stats["placeholderTint"] = stats.get("placeholderTint", 0) + 1
                else:
                    mode = img.get("mode") or "simple"
                    aspect = img.get("aspect") or "stretch"
                    if mode == "sliced":
                        layer = _nine_patch(src, (w, h), img.get("slice") or [0, 0, 0, 0])
                    elif mode == "tiled":
                        layer = _tile(src, (w, h))
                    elif mode == "filled":
                        layer = src.resize((w, h), RESAMPLE)
                        amount = float(img.get("fillAmount") or 1.0)
                        fill = (img.get("fill") or "horizontal").lower()
                        if amount < 0.999:
                            if "horizontal" in fill:
                                layer = layer.crop((0, 0, max(1, int(w * amount)), h))
                            else:
                                layer = layer.crop((0, 0, w, max(1, int(h * amount))))
                            w, h = layer.size
                    elif aspect == "keep":
                        layer = _fit_aspect(src, (w, h))
                    else:
                        layer = src.resize((w, h), RESAMPLE)
                    layer = _apply_tint(layer, img, alpha)
                    if layer.size != (w, h):
                        if layer.width > w or layer.height > h:
                            layer = layer.crop((0, 0, w, h))
                        else:
                            padded = Image.new("RGBA", (w, h), (0, 0, 0, 0))
                            padded.paste(layer, (0, 0), layer)
                            layer = padded
                    # `rot` 是 `RectTransform.localRotation` 的绕 Z 轴角度（度）。
                    # Unity 的 Z 正值在屏幕坐标里逆时针，PIL 的 `rotate` 正角度也是
                    # 逆时针但图像 y 轴朝下，故取 `-rot`；`expand=True` 撑大画布后按
                    # 原 rect 中心对回去。必须放在尺寸归一化之后，否则外边会被裁掉。
                    #
                    # 只对**非正方形**节点启用：正方形贴图旋转后轮廓不变，`rotate`
                    # 的双线性重采样只会给边缘糊一层抗锯齿，白赚噪声——实测
                    # `catalog` 97.95→97.91、`entrance` 99.67→99.65 就是这么掉的。
                    # 正方形节点（`Circle2`/`UVMove` 这类圆形光晕）直接跳过。
                    # `rot` 暂不启用。两次实验（全量启用、以及只对非正方形启用）都让
                    # `catalog` 97.95→97.91、`entrance` 99.67→99.65 变差，说明这批
                    # `rot` 值大多不可信——可能的来源是 `m_LocalRotation` 的四元数
                    # 分解方式有误，或这些是动画关键帧的中间态。项目侧仍在用它们
                    # （`canvas.rotate`），两边因此对不齐；要修得先从 CAB 里重新解
                    # 绕 Z 角度，别在这里绕过。
                    rot = float(node.get("rot") or 0.0)
                    if abs(rot) > 0.01:
                        stats["rotSkipped"] = stats.get("rotSkipped", 0) + 1
                    layer = clip_to(layer, (x, y), mask_clips(node))
                    if layer is not None:
                        base.alpha_composite(layer, (x, y))
                        stats["drawn"] += 1

        text = node.get("text")
        if text and text.get("raw"):
            # `fonts/RPG_CN.ttf` 是 SDF 字体（配套 `RPG_CN_SDF_Char_*_Atlas.png`），
            # FreeType 解不出合成字形。文字不参与像素对比，只登记区域，
            # 几何/字号/颜色由 `gate_geometry` 与 assets 数据保证。
            stats.setdefault("textBoxes", []).append([x, y, w, h])
            r, g, b = _hex_color(text.get("color") or "#ffffff")
            a = int(255 * float(text.get("colorAlpha") or 1.0) * alpha)
            if a <= 0:
                continue
            stats["text"] += 1

    out_path.parent.mkdir(parents=True, exist_ok=True)
    base.convert("RGB").save(out_path)
    return stats


def compare(state_png: Path, probe_png: Path, tol: int = 2, skip: list[list[int]] | None = None) -> dict:
    a = Image.open(state_png).convert("RGB")
    b = Image.open(probe_png).convert("RGB")
    if a.size != b.size:
        return {"state": state_png.stem, "sizeMismatch": [a.size, b.size]}
    # 这里原先有一行 `diff = Image.new("RGB", a.size)`，变量创建后从未写入
    # 也从未保存——差异图从没生成过。定位差异请用 `tool/diff_grid.py`。
    pa, pb = a.load(), b.load()
    w, h = a.size
    worst = 0
    count = 0
    acc = 0
    seen = 0
    total = w * h
    # 文字框向外扩 4px：参考侧不渲染字形，而项目的 `TextPainter` 居中绘制、
    # 字距与行高会让字形溢出节点矩形；不外扩就会把「框边缘露出的字」算成像素差。
    boxes = [[b[0] - 4, b[1] - 4, b[2] + 8, b[3] + 8] for b in (skip or [])]
    for yy in range(h):
        in_row = [b for b in boxes if b[1] <= yy < b[1] + b[3]]
        for xx in range(w):
            if any(b[0] <= xx < b[0] + b[2] for b in in_row):
                continue
            ca, cb = pa[xx, yy], pb[xx, yy]
            seen += 1
            d = max(abs(ca[0] - cb[0]), abs(ca[1] - cb[1]), abs(ca[2] - cb[2]))
            acc += d
            if d > tol:
                count += 1
                worst = max(worst, d)
    skipped = sum(b[2] * b[3] for b in (skip or []))
    compared = max(1, total - skipped)
    count = min(count, compared)  # text 盒可能互相重叠，跳过面积别把分母压小于分子
    return {"state": state_png.stem, "diff": count, "total": compared,
            "worst": worst, "coverage": round(100.0 * (compared - count) / compared, 2),
            "meanAbs": round(acc / max(1, seen), 2)}


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", help="只渲染指定状态")
    ap.add_argument("--compare", action="store_true", help="渲染后与 build/render_probe 对比")
    ap.add_argument("--no-clip", action="store_true",
                    help="关闭 mask 继承裁剪，用于分因实验")
    ap.add_argument("--resample", default="bilinear",
                    choices=["nearest", "bilinear", "bicubic", "lanczos"],
                    help="贴图缩放用的重采样。Flutter 的 FilterQuality.medium 约等于 bilinear")
    ap.add_argument("--tol", type=int, default=8,
                    help="逐像素容差。两个实现不是同一渲染器，tol=2 会把 sRGB/合成舍入差全算进去")
    args = ap.parse_args(argv)

    global RESAMPLE, NO_CLIP
    NO_CLIP = bool(args.no_clip)
    RESAMPLE = {"nearest": Image.NEAREST, "bilinear": Image.BILINEAR,
                "bicubic": Image.BICUBIC, "lanczos": Image.LANCZOS}[args.resample]
    if not STATES.is_dir() or not SPRITES.is_dir():
        print("环境未就绪：缺少 assets/data/states 或 sprites/", file=sys.stderr)
        return 2

    names = ([args.state] if args.state else sorted(p.stem for p in STATES.glob("*.json")))
    failures = 0
    for name in names:
        out = OUT / f"{name}.png"
        stats = render_state(name, out)
        print(f"render {name}: nodes={stats['nodes']} drawn={stats['drawn']} text={stats['text']} "
              f"inactive={stats['skippedInactive']} missing={stats['missingSprite']} solidRect={stats.get('solidRect',0)} -> {out}")
        if args.compare:
            probe = PROBE / f"{name}.png"
            if not probe.exists():
                print(f"  skip compare {name}: 缺少 {probe}")
                continue
            res = compare(out, probe, args.tol, stats.get("textBoxes"))
            if "sizeMismatch" in res:
                print(f"  FAIL {name} 尺寸不一致 {res['sizeMismatch']}")
                failures += 1
                continue
            flag = "PASS" if res["diff"] == 0 else "DIFF"
            print(f"  {flag} {name} diff={res['diff']} total={res['total']} "
                  f"worst={res['worst']} match={res['coverage']}% meanAbs={res['meanAbs']}")
            if res["diff"] != 0:
                failures += 1
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
