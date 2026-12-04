#!/usr/bin/env python3
"""把 hsrext 解出的裸节点（CAB + .resS）重新封装成标准 `UnityFS` bundle。

为什么要这一步：官方 `.block` 是 `ENCR` 容器 + Oodle(6/7) 压缩。
- hsrext 能解 `ENCR`/Oodle，吐出裸节点（`CAB-<hash>` 与 `<CAB>.resS`）；
- 但这些裸节点是「SerializedFile + 资源流」，没有 bundle 外壳，UnityPy 会把它误判成
  AssetBundle 去解析、AssetRipper 干脆不认（`could not find any valid assets`）；
- 而 AssetRipper 又读不了 Oodle 块（`Bundle compression '6' isn't supported`）。

于是：hsrext 解 → 本脚本按 `UnityFS` v6 布局**裸存**（不压缩）重封 → 交给 AssetRipper。
AssetRipper 带 `global-metadata.dat` / `GameAssembly.dll` 就能补出 il2cpp typtree，
这正是本地缺的那一块（UnityPy 报 `read_str out of bounds` 就是因为没有 typtree）。

UnityFS v6 布局（全部大端）：

    "UnityFS\\0"                     16B 签名（\\0 填充）
    version                u32      6
    unityVersion           串        "2019.4.34f1\\0"
    unityRevision          串        "2019.4.34f1\\0"
    size                   i64      文件总长
    compressedBlocksInfoSize   u32
    uncompressedBlocksInfoSize u32
    flags                  u32      0x40 = blocksInfo 在数据之后；低 6 位 = 默认压缩类型(0=none)
    <数据块，每块按 16B 对齐>
    <blocksInfo>
        blockCount u32；每块 { uncompressedSize u32, compressedSize u32, flags u16 }
        nodeCount  u32；每节点 { offset i64, size i64, flags u32, path 串 }

用法：

    python3 tool/pack_unityfs.py --in-dir <hsrext 输出的 bundle 目录> --out <bundle 文件>
    python3 tool/pack_unityfs.py --in-dir ... --out ... --verify   # 用 UnityPy 回读自检
"""
from __future__ import annotations

import argparse
import os
import struct
import sys
from pathlib import Path

# 签名长度：Unity 官方是 16B（`UnityFS\0` + 8 个 \0），AssetRipper 的
# `BundleHeader.Read` 按 20B 取，两种都要能出，所以给个开关。
SIGNATURE_8 = b"UnityFS\x00"
SIGNATURE_16 = b"UnityFS\x00" + b"\x00" * 8
SIGNATURE_20 = b"UnityFS\x00" + b"\x00" * 12
SIGNATURE = SIGNATURE_16
VERSION = 6
UNITY_VERSION = "2019.4.34f1"
ALIGN = 16
# Unity 的 bundle flags：0x80 = blocksInfo 在数据之后，0x200 = blocksInfo 未压缩，
# 低 6 位 = 数据块压缩类型（0 = 裸存）。写成 0x40 会被当成「blocksInfo 紧跟头部」，
# AssetRipper 于是在文件末尾去读 blocksInfo 而越界。
FLAG_INFO_AT_END = 0x80
FLAG_INFO_UNCOMPRESSED = 0x200
FLAG_INFO_AFTER_HEADER = 0x40


def _cstr(text: str) -> bytes:
    return text.encode("utf-8") + b"\x00"


def _collect(in_dir: str) -> list[tuple[str, bytes]]:
    """按 `CAB-*` 优先、`*.resS` 其次的顺序收集节点（顺序影响 offset，保持稳定）。"""
    names = sorted(os.listdir(in_dir))
    main = [n for n in names if n.startswith("CAB-") and not n.endswith(".resS")]
    res = [n for n in names if n.endswith(".resS")]
    entries: list[tuple[str, bytes]] = []
    for name in main + res:
        path = os.path.join(in_dir, name)
        if not os.path.isfile(path):
            continue
        with open(path, "rb") as fh:
            entries.append((name, fh.read()))
    return entries


def pack(in_dir: str, out_path: str, sig_len: int = 8, pad: int = 0) -> dict:
    entries = _collect(in_dir)
    if not entries:
        raise SystemExit(f"目录里没有可封装的节点：{in_dir}")

    header = bytearray()
    header += {8: SIGNATURE_8, 16: SIGNATURE_16, 20: SIGNATURE_20}[sig_len]
    header += struct.pack(">I", VERSION)
    header += _cstr(UNITY_VERSION)
    header += _cstr(UNITY_VERSION)
    size_pos = len(header)
    header += struct.pack(">q", 0)          # size 占位
    header += struct.pack(">I", 0)          # compressedBlocksInfoSize 占位
    header += struct.pack(">I", 0)          # uncompressedBlocksInfoSize 占位
    header += struct.pack(">I", FLAG_INFO_AT_END | FLAG_INFO_AFTER_HEADER)

    # 布局：header → blocksInfo → 数据块。blocksInfo 紧跟头部（flags 0x40），
    # 这是 Unity 最常见、也是 AssetRipper 的 `else` 分支（position = basePosition + headerSize）默认。
    info = bytearray()
    info += b"\x00" * pad
    info += struct.pack(">I", len(entries))
    for _name, data in entries:
        info += struct.pack(">IIH", len(data), len(data), 0)   # 块记录 10B：u32 + u32 + u16（反编译确认 StorageBlock.Read 读 u16 flags）
    info += struct.pack(">I", len(entries))
    offsets: list[int] = []
    # 先把节点表位置留出来，等 offset 算完再回填
    node_pos = len(info)
    for name, _data in entries:
        info += struct.pack(">qqI", 0, 0, 0) + _cstr(name)     # {offset, size, blobIndex}
    # 注意：不要给 blocksInfo 尾部补对齐字节。AssetRipper 的 ReadMetadata 会校验
    # “实际消耗字节数 == UncompressedBlocksInfoSize”，多补 N 字节就报
    # `Read 163 but expected 168 while reading bundle metadata`。

    # 节点 offset 必须是**相对数据区起点**的偏移（BundleFileBlockReader 按 BlockIndex
    # 找到存储块后再加 offset），而且第三字段 BlobIndex 是**存储块索引**而不是 flags：
    # 每写一个节点就单开一个块，索引正好是序号。
    data_start = len(header)
    body = bytearray()
    for _index, (_name, data) in enumerate(entries):
        # 块必须**紧排**：BundleFileBlockReader 用 StorageBlocks[i].UncompressedSize
        # 累加来定位节点，块之间插入任何填充字节都会让后续节点 offset 落空。
        offsets.append(len(body))
        body += data

    # 回填节点 offset/size
    cursor = node_pos
    for index, ((name, data), offset) in enumerate(zip(entries, offsets)):
        info[cursor:cursor + 20] = struct.pack(">qqI", offset, len(data), index)
        cursor += 20 + len(name.encode("utf-8")) + 1

    total = len(header) + len(body) + len(info)
    header[size_pos:size_pos + 8] = struct.pack(">q", total)
    header[size_pos + 8:size_pos + 12] = struct.pack(">I", len(info))
    header[size_pos + 12:size_pos + 16] = struct.pack(">I", len(info))

    os.makedirs(os.path.dirname(os.path.abspath(out_path)) or ".", exist_ok=True)
    with open(out_path, "wb") as fh:
        # 顺序必须与 flags 一致：header → 数据块 → blocksInfo（0x80 = blocksInfo 在数据之后）
        fh.write(bytes(header))
        fh.write(bytes(body))
        fh.write(bytes(info))
    return {
        "out": out_path,
        "bytes": total,
        "nodes": [n for n, _ in entries],
        "blocks": len(entries),
    }


def verify(bundle: str) -> dict:
    """自洽回读：按 AssetRipper 的读法逐段校验（UnityPy 的 UnityFS 分支要求
    blocksInfo hash + LZ4/压缩位，对未压缩重封装体不可靠，这里不依赖它）。"""
    raw = Path(bundle).read_bytes()
    pos = 0

    def take(n: int) -> bytes:
        nonlocal pos
        chunk = raw[pos:pos + n]
        if len(chunk) != n:
            raise ValueError(f"bundle 截断：需要 {n} 字节，剩余 {len(chunk)}")
        pos += n
        return chunk

    def cstr() -> str:
        nonlocal pos
        end = raw.index(b"\x00", pos)
        text = raw[pos:end].decode("utf-8")
        pos = end + 1
        return text

    sig = take(8)
    if sig != SIGNATURE_8:
        raise ValueError(f"签名不对：{sig!r}")
    version = int.from_bytes(take(4), "big")
    unity_a = cstr()
    unity_b = cstr()
    size = int.from_bytes(take(8), "big", signed=True)
    compressed_info = int.from_bytes(take(4), "big")
    uncompressed_info = int.from_bytes(take(4), "big")
    flags = int.from_bytes(take(4), "big")
    if size != len(raw):
        raise ValueError(f"size 字段 {size} 与实际长度 {len(raw)} 不一致")

    # blocksInfo 在末尾（flags 0x80）：起点 = size - compressed_info
    info_pos = len(raw) - compressed_info
    if info_pos < pos:
        raise ValueError("blocksInfo 起点落在 header 内")
    cur = info_pos + 16                      # 先跳过 Hash128
    block_count = int.from_bytes(raw[cur:cur + 4], "big")
    cur += 4
    blocks = []
    for _ in range(block_count):
        unc = int.from_bytes(raw[cur:cur + 4], "big")
        comp = int.from_bytes(raw[cur + 4:cur + 8], "big")
        blk_flags = int.from_bytes(raw[cur + 8:cur + 10], "big")
        cur += 10
        blocks.append({"uncompressed": unc, "compressed": comp, "flags": blk_flags})
    node_count = int.from_bytes(raw[cur:cur + 4], "big")
    cur += 4
    nodes = []
    for _ in range(node_count):
        offset = int.from_bytes(raw[cur:cur + 8], "big", signed=True)
        node_size = int.from_bytes(raw[cur + 8:cur + 16], "big", signed=True)
        blob = int.from_bytes(raw[cur + 16:cur + 20], "big")
        cur += 20
        end = raw.index(b"\x00", cur)
        path = raw[cur:end].decode("utf-8")
        cur = end + 1
        nodes.append({"path": path, "offset": offset, "size": node_size, "blob": blob})
    if cur != len(raw):
        raise ValueError(f"blocksInfo 多读/少读：收在 {cur}，应为 {len(raw)}")
    return {
        "version": version,
        "unity": unity_a,
        "flags": flags,
        "uncompressedBlocksInfoSize": uncompressed_info,
        "blocks": blocks,
        "nodes": nodes,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--in-dir", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--verify", action="store_true")
    ap.add_argument("--sig-len", type=int, default=8, choices=(8, 16, 20))
    ap.add_argument("--pad", type=int, default=0, help="blocksInfo 前插入的填充字节数（对齐探测用）")
    args = ap.parse_args()

    info = pack(args.in_dir, args.out, args.sig_len, args.pad)
    print(f"packed {info['out']} nodes={len(info['nodes'])} blocks={info['blocks']} bytes={info['bytes']}")
    if args.verify:
        try:
            print("verify", verify(args.out))
        except Exception as exc:  # noqa: BLE001 - 回读失败要原样报出来
            print(f"verify-fail {type(exc).__name__}: {exc}")
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
