"""`ENCR` 包裹的 UnityFS 容器解析。

一个 `.block` 文件是**多 bundle 容器**：从 0 开始串接若干 `ENCR\\0` 段，每段是一个
完整 UnityFS bundle。所有整数是大端。

头部布局（实测 + 对照 AnimeStudio BundleFile.cs ENCR 分支）：

   0x00  4B   "ENCR"
   0x04  1B   0x00
   0x05  8B   bundle_size      (BE, 从本段起点算起)
   0x0D  4B   blockInfo 压缩后长度
   0x11  4B   blockInfo 解压后长度
   0x15  4B   flags            (低 6 位 = 块压缩类型, 0x40 = blocksInfo 在头后)
   0x19        blockInfo 数据

压缩类型：0 = 裸数据，2/3 = LZ4，6/7/9 = Oodle（7 再套一层 Mr0k）。
"""

from __future__ import annotations

import struct
from dataclasses import dataclass, field
from pathlib import PurePosixPath

from .crypto import Constants, CryptoError, decrypt_mr0k
from .oodle import Oodle, OodleError

try:  # lz4 是唯一的外部依赖（手册 0.6.3）
    from lz4.block import decompress as lz4_decompress
except ImportError:  # pragma: no cover - 环境门禁负责报错
    lz4_decompress = None  # type: ignore[assignment]

MAGIC = b"ENCR"
HEADER_AFTER_MAGIC = 20          # size(8) + compressed(4) + uncompressed(4) + flags(4)
COMPRESSION_MASK = 0x3F
FLAG_BLOCKS_INFO_AT_END = 0x80
FLAG_UNCOMPRESSED_HASH = 0x200

COMPRESSION_NAMES = {
    0: "none",
    2: "lz4",
    3: "lz4hc",
    6: "oodle",
    7: "oodle+mr0k",
    9: "oodle-alt",
}


class BundleError(RuntimeError):
    """容器结构非法（魔数、长度、偏移越界）。"""


@dataclass(frozen=True)
class Block:
    uncompressed_size: int
    compressed_size: int
    flags: int

    @property
    def compression(self) -> int:
        return self.flags & COMPRESSION_MASK


@dataclass(frozen=True)
class Node:
    offset: int
    size: int
    flags: int
    path: str


@dataclass
class Bundle:
    offset: int
    size: int
    flags: int
    blocks: list[Block] = field(default_factory=list)
    nodes: list[Node] = field(default_factory=list)
    payload: bytes = b""
    warnings: list[str] = field(default_factory=list)

    @property
    def block_info_compression(self) -> int:
        return self.flags & COMPRESSION_MASK

    @property
    def compression_name(self) -> str:
        return COMPRESSION_NAMES.get(self.block_info_compression, f"unknown({self.block_info_compression})")

    def files(self) -> list[tuple[str, bytes]]:
        """按节点切出文件内容；单个节点越界只跳过并记 warning（手册 0.6.4 第 3 条）。"""
        result: list[tuple[str, bytes]] = []
        total = len(self.payload)
        for node in self.nodes:
            start = node.offset
            end = start + node.size
            if start < 0 or node.size < 0 or end > total:
                self.warnings.append(
                    f"节点越界已跳过：{node.path!r} {start}+{node.size} of {total}"
                )
                continue
            result.append((node.path, self.payload[start:end]))
        return result


def _decompress(
    data: bytes,
    compression: int,
    expected_size: int,
    oodle: Oodle,
    constants: Constants,
) -> bytes:
    if compression == 0:
        if len(data) != expected_size:
            raise BundleError(f"裸块长度 {len(data)} != 声明 {expected_size}")
        return data
    if compression in (2, 3):
        if lz4_decompress is None:
            raise BundleError("缺少 lz4：python3 -m pip install lz4")
        out = lz4_decompress(data, uncompressed_size=expected_size)
        if len(out) != expected_size:
            raise BundleError(f"LZ4 解压长度 {len(out)} != 声明 {expected_size}")
        return out
    if compression in (6, 7, 9):
        payload = decrypt_mr0k(data, constants) if compression == 7 else data
        return oodle.decompress(payload, expected_size)
    raise BundleError(f"不支持的压缩类型 {compression}")


def _parse_info(info: bytes) -> tuple[list[Block], list[Node]]:
    if len(info) < 8:
        raise BundleError(f"blockInfo 过短：{len(info)} 字节")
    cursor = 0
    block_count = struct.unpack_from(">I", info, cursor)[0]
    cursor += 4
    blocks: list[Block] = []
    for index in range(block_count):
        if cursor + 10 > len(info):
            raise BundleError(f"blockInfo 在 block {index} 处截断")
        uncompressed, compressed, flags = struct.unpack_from(">IIH", info, cursor)
        cursor += 10
        blocks.append(Block(uncompressed, compressed, flags))
    if cursor + 4 > len(info):
        raise BundleError("blockInfo 缺少 node 数量字段")
    node_count = struct.unpack_from(">I", info, cursor)[0]
    cursor += 4
    nodes: list[Node] = []
    for index in range(node_count):
        if cursor + 20 > len(info):
            raise BundleError(f"blockInfo 在 node {index} 处截断")
        offset, size, flags = struct.unpack_from(">qqI", info, cursor)
        cursor += 20
        end = info.find(b"\0", cursor)
        if end < 0:
            raise BundleError(f"node {index} 路径缺少 NUL 终止符")
        path = info[cursor:end].decode("utf-8", "replace")
        cursor = end + 1
        nodes.append(Node(offset, size, flags, path))
    return blocks, nodes


def parse_container(
    source: bytes,
    oodle: Oodle,
    constants: Constants,
) -> list[Bundle]:
    """把一个 `.block` 的多 bundle 容器逐段解析出来。"""
    bundles: list[Bundle] = []
    cursor = 0
    total = len(source)
    while cursor < total:
        segment_start = cursor
        if source[cursor : cursor + 4] != MAGIC:
            tail = source[cursor : cursor + 32].hex()
            raise BundleError(
                f"0x{cursor:x} 处不是 ENCR 魔数（尾随 {total - cursor} 字节）：{tail}"
            )
        if cursor + 5 + HEADER_AFTER_MAGIC > total:
            raise BundleError(f"0x{cursor:x} 处头部被截断")
        if source[cursor + 4] != 0:
            raise BundleError(f"0x{cursor:x} 处 ENCR 后缺少 NUL")

        size, compressed_info_size, uncompressed_info_size, flags = struct.unpack_from(
            ">qIII", source, cursor + 5
        )
        header_end = cursor + 5 + HEADER_AFTER_MAGIC
        bundle_end = cursor + size
        if size <= 0 or bundle_end > total:
            raise BundleError(
                f"0x{cursor:x} 处 bundle 尺寸非法：size={size} end={bundle_end} file={total}"
            )

        info_start = header_end
        info_end = info_start + compressed_info_size
        if info_end > bundle_end:
            raise BundleError(
                f"0x{cursor:x} 处 blockInfo 越过 bundle 末端："
                f"{info_end} > {bundle_end}"
            )
        blocks, nodes = _parse_info(
            _decompress(
                source[info_start:info_end],
                flags & COMPRESSION_MASK,
                uncompressed_info_size,
                oodle,
                constants,
            )
        )

        cursor = info_end
        payload = bytearray()
        for index, block in enumerate(blocks):
            block_end = cursor + block.compressed_size
            if block_end > bundle_end:
                raise BundleError(
                    f"0x{cursor:x} 处 block {index} 越过 bundle 末端："
                    f"{block_end} > {bundle_end}"
                )
            payload.extend(
                _decompress(
                    source[cursor:block_end],
                    block.compression,
                    block.uncompressed_size,
                    oodle,
                    constants,
                )
            )
            cursor = block_end

        bundles.append(
            Bundle(
                offset=segment_start,
                size=size,
                flags=flags,
                blocks=blocks,
                nodes=nodes,
                payload=bytes(payload),
            )
        )
        # bundle 内可能有对齐填充，跳到声明末端
        cursor = bundle_end
    return bundles


def safe_relative_path(path: str) -> PurePosixPath:
    """拒绝绝对路径与 `..`，避免容器内的路径穿越写到输出目录之外。"""
    relative = PurePosixPath(path)
    if relative.is_absolute() or ".." in relative.parts:
        raise BundleError(f"节点路径越界：{path!r}")
    return relative
