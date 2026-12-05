#!/usr/bin/env python3
"""从官方 `CAB-*` 直接导出 `Texture2D` 像素（无需 type tree、无需 AssetRipper）。

布局依据（AssetRipper `Texture2D.Read` / `Texture.Read` 反编译，Unity 2019.4 Release）：
  1. `m_Name`                 aligned string
  2. `m_ForcedFallbackFormat` i32      ← `Texture.Read`
  3. `m_DownscaleFallback`    bool，随后 align 4
  4. `m_Width / m_Height / m_CompleteImageSize` i32 ×3
  5. `m_TextureFormat / m_MipCount` i32 ×2
  6. `m_IsReadable / m_IsPreProcessed / m_IgnoreMasterTextureLimit / m_StreamingMipmaps` bool ×4
  7. align 4 → `m_StreamingMipmapsPriority` i32 → align 4
  8. `m_ImageCount / m_TextureDimension` i32 ×2
  9. `GLTextureSettings` = filterMode i32, aniso i32, mipBias f32, wrapU/V/W i32
 10. `m_LightmapFormat / m_ColorSpace` i32 ×2
 11. `image data`  aligned byte array（内联；`m_StreamData` 非空时通常为 0 长）
 12. `m_StreamData` = offset u32, size u32, path aligned string（指向同名 `.resS`）

格式（Unity `TextureFormat` 枚举里本项目会遇到的几个）：
  4 = RGBA32（未压缩）、10 = DXT1、12 = DXT5、25 = BC7、24 = BC6H

用法：
  python3 tool/export_mhy_texture.py CAB-xxxx [--out DIR] [--index N]
  python3 tool/export_mhy_texture.py --dir <bundle 目录> --out DIR   # 批量
"""

from __future__ import annotations

import argparse
import struct
import sys
from pathlib import Path

import texture2ddecoder
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tool.probe_mhy_cab import parse_cab  # noqa: E402

FORMAT_RGBA32 = 4
FORMAT_DXT1 = 10
FORMAT_DXT5 = 12
FORMAT_BC6H = 24
FORMAT_BC7 = 25

FORMAT_NAMES = {
    3: "RGB24", 4: "RGBA32", 5: "ARGB32", 10: "DXT1", 12: "DXT5",
    24: "BC6H", 25: "BC7", 63: "ASTC_RGBA_4x4",
}


def read_align_string(data: bytes, pos: int) -> tuple[str, int]:
    length, = struct.unpack_from("<i", data, pos)
    pos += 4
    if length < 0 or length > 1 << 20:
        raise ValueError(f"字符串长度非法：{length}")
    text = data[pos:pos + length].decode("utf-8", "replace")
    pos = (pos + length + 3) & ~3
    return text, pos


class Texture2D:
    def __init__(self, **kw):
        self.__dict__.update(kw)

    def __repr__(self) -> str:
        return (f"Texture2D({self.name!r} {self.width}x{self.height} "
                f"fmt={FORMAT_NAMES.get(self.format, self.format)} mip={self.mip_count})")


def parse_texture2d(data: bytes, start: int) -> Texture2D:
    p = start
    name, p = read_align_string(data, p)
    forced, = struct.unpack_from("<i", data, p); p += 4
    downscale = data[p]; p += 1
    p = (p + 3) & ~3
    width, height, complete = struct.unpack_from("<iii", data, p); p += 12
    fmt, mip = struct.unpack_from("<ii", data, p); p += 8
    readable, pre_processed = data[p], data[p + 1]
    ignore_limit, streaming_mips = data[p + 2], data[p + 3]
    p += 4
    p = (p + 3) & ~3
    priority, = struct.unpack_from("<i", data, p); p += 4
    p = (p + 3) & ~3
    image_count, dimension = struct.unpack_from("<ii", data, p); p += 8
    filter_mode, aniso, mip_bias = struct.unpack_from("<iif", data, p); p += 12
    wrap_u, wrap_v, wrap_w = struct.unpack_from("<iii", data, p); p += 12
    lightmap_format, color_space = struct.unpack_from("<ii", data, p); p += 8
    inline_len, = struct.unpack_from("<i", data, p); p += 4
    inline = data[p:p + inline_len]
    p = (p + inline_len + 3) & ~3
    stream_offset, stream_size = struct.unpack_from("<II", data, p); p += 8
    stream_path, p = read_align_string(data, p)
    return Texture2D(
        name=name, forced_fallback=forced, downscale_fallback=bool(downscale),
        width=width, height=height, complete_image_size=complete, format=fmt,
        mip_count=mip, is_readable=bool(readable), is_pre_processed=bool(pre_processed),
        ignore_master_texture_limit=bool(ignore_limit), streaming_mipmaps=bool(streaming_mips),
        streaming_mipmaps_priority=priority, image_count=image_count, dimension=dimension,
        filter_mode=filter_mode, aniso=aniso, mip_bias=mip_bias,
        wrap_u=wrap_u, wrap_v=wrap_v, wrap_w=wrap_w,
        lightmap_format=lightmap_format, color_space=color_space,
        inline_image=inline, stream_offset=stream_offset, stream_size=stream_size,
        stream_path=stream_path, data_end=p,
    )


def _raw_payload(cab_path: Path, tex: Texture2D) -> bytes:
    if tex.inline_image:
        return tex.inline_image
    if not tex.stream_size:
        raise ValueError(f"{cab_path.name}: {tex.name} 既无内联数据也无 stream 数据")
    ress = cab_path.with_name(cab_path.name + ".resS")
    if not ress.exists():
        # hsrext 有时把 .resS 写成去掉前缀的兄弟文件
        alt = cab_path.parent / (cab_path.name + ".resS")
        raise FileNotFoundError(f"找不到资源流 {ress}（也检查过 {alt}）")
    data = ress.read_bytes()
    end = tex.stream_offset + tex.stream_size
    if end > len(data):
        raise ValueError(f"{cab_path.name}: stream 越界 {end} > {len(data)}")
    return data[tex.stream_offset:end]


def decode_to_rgba(tex: Texture2D, payload: bytes) -> bytes:
    w, h = tex.width, tex.height
    if tex.format == FORMAT_RGBA32:
        if len(payload) < w * h * 4:
            raise ValueError(f"{tex.name}: RGBA32 数据不足 {len(payload)} < {w * h * 4}")
        return payload[:w * h * 4]
    if tex.format == FORMAT_BC7:
        return texture2ddecoder.decode_bc7(payload, w, h)
    if tex.format == FORMAT_DXT5:
        return texture2ddecoder.decode_bc3(payload, w, h)
    if tex.format == FORMAT_DXT1:
        return texture2ddecoder.decode_bc1(payload, w, h)
    if tex.format == FORMAT_BC6H:
        return texture2ddecoder.decode_bc6(payload, w, h)
    raise NotImplementedError(f"{tex.name}: 暂不支持的格式 {tex.format} "
                              f"({FORMAT_NAMES.get(tex.format, '?')})")


def export_texture(cab_path: Path, tex: Texture2D, out_path: Path) -> dict:
    payload = _raw_payload(cab_path, tex)
    rgba = decode_to_rgba(tex, payload)
    image = Image.frombytes("RGBA", (tex.width, tex.height), rgba, "raw", "BGRA" if tex.format == FORMAT_RGBA32 else "RGBA")
    image = image.transpose(Image.FLIP_TOP_BOTTOM)  # Unity 纹理原点在左下
    out_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(out_path)
    return {"name": tex.name, "width": tex.width, "height": tex.height,
            "format": FORMAT_NAMES.get(tex.format, tex.format), "out": str(out_path)}


def textures_in_cab(cab_path: Path) -> list[Texture2D]:
    info = parse_cab(cab_path)
    data = cab_path.read_bytes()
    result = []
    for obj in info["objects"]:
        if obj["classID"] != 28:
            continue
        result.append(parse_texture2d(data, obj["byteStart"]))
    return result


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("cabs", nargs="*")
    ap.add_argument("--dir", help="批量：遍历该目录下所有 CAB-*")
    ap.add_argument("--out", default="build/mhy_textures")
    ap.add_argument("--list", action="store_true", help="只列出，不导出")
    args = ap.parse_args()

    targets: list[Path] = []
    if args.dir:
        targets += [p for p in sorted(Path(args.dir).rglob("CAB-*")) if not p.name.endswith(".resS")]
    targets += [Path(p) for p in args.cabs]

    out_dir = Path(args.out)
    exported = 0
    errors = 0
    for cab in targets:
        try:
            textures = textures_in_cab(cab)
        except Exception as exc:
            print(f"skip {cab.name}: {type(exc).__name__}: {exc}", file=sys.stderr)
            errors += 1
            continue
        for tex in textures:
            if args.list:
                print(f"{cab.name}  {tex!r}  stream={tex.stream_offset}+{tex.stream_size}")
                continue
            name = tex.name.replace("/", "_") or cab.stem
            # 同名纹理在多个 bundle 里尺寸可能不同（如 `8007` 同时有 128×128 与 2048×2048），
            # 直接覆盖会让 sprite 复核拿到错的图。尺寸不同时加 `_WxH` 后缀保留两份。
            out_path = out_dir / f"{name}.png"
            if out_path.exists():
                try:
                    with Image.open(out_path) as prev:
                        same = prev.size == (tex.width, tex.height)
                except Exception:
                    same = False
                if not same:
                    out_path = out_dir / f"{name}_{tex.width}x{tex.height}.png"
            try:
                info = export_texture(cab, tex, out_path)
            except Exception as exc:
                print(f"fail {cab.name} {tex.name}: {type(exc).__name__}: {exc}", file=sys.stderr)
                errors += 1
                continue
            print(f"export {info['name']} {info['width']}x{info['height']} {info['format']} -> {info['out']}")
            exported += 1
    if not args.list:
        print(f"done exported={exported} errors={errors}")
    return 1 if errors and not exported else 0


if __name__ == "__main__":
    raise SystemExit(main())
