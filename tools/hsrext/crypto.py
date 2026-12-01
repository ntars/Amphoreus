"""Mr0k 解密与 AES-128 逆变换（HSR `ENCR` block 用）。

常量不在本文件硬编码：运行时从本机 AnimeStudio 源码解析（手册 0.6.3「常量在运行时
从 AnimeStudio 源码解析」）。这样游戏更新换密钥时只需更新那份只读源码，本仓库不变。

算法来源（逐行对照，非复制）：
  AnimeStudio/Crypto/Mr0kUtils.cs  Decrypt()
  AnimeStudio/Crypto/AES.cs        Decrypt()
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

MR0K_ARRAYS = ("Mr0kExpansionKey", "Mr0kInitVector", "Mr0kBlockKey")
AES_ARRAYS = (
    "ShiftRowsTableInv",
    "LookupSBoxInv",
    "LookupG9",
    "LookupG11",
    "LookupG13",
    "LookupG14",
)
MR0K_MAGIC = b"mr0k"


class CryptoError(RuntimeError):
    """常量缺失、长度不符或密文结构非法。"""


@dataclass(frozen=True)
class Constants:
    """从 AnimeStudio 源码解析出的全部常量。"""

    expansion_key: bytes
    init_vector: bytes
    block_key: bytes
    shift_rows_inv: bytes
    sbox_inv: bytes
    g9: bytes
    g11: bytes
    g13: bytes
    g14: bytes

    def tables(self) -> dict[str, bytes]:
        return {
            "ShiftRowsTableInv": self.shift_rows_inv,
            "LookupSBoxInv": self.sbox_inv,
            "LookupG9": self.g9,
            "LookupG11": self.g11,
            "LookupG13": self.g13,
            "LookupG14": self.g14,
        }


def _parse_byte_array(source: str, name: str) -> bytes:
    pattern = re.compile(
        rf"(?:public\s+)?static\s+(?:readonly\s+)?byte\[\]\s+{re.escape(name)}"
        r"\s*=\s*(?:new\s+byte\[\s*\w*\s*\]\s*)?\{(.*?)\};",
        re.S,
    )
    match = pattern.search(source)
    if match is None:
        raise CryptoError(f"AnimeStudio 源码里找不到字节数组 {name}")
    values = [int(token, 16) for token in re.findall(r"0x([0-9A-Fa-f]{2})", match.group(1))]
    if not values:
        raise CryptoError(f"字节数组 {name} 为空")
    if any(value > 0xFF for value in values):
        raise CryptoError(f"字节数组 {name} 含越界值")
    return bytes(values)


def load_constants(anime_studio_src: Path) -> Constants:
    """读取 CryptoHelper.cs 与 AES.cs，解析全部常量并校验长度。"""
    crypto_cs = anime_studio_src / "AnimeStudio/Crypto/CryptoHelper.cs"
    aes_cs = anime_studio_src / "AnimeStudio/Crypto/AES.cs"
    for path in (crypto_cs, aes_cs):
        if not path.is_file():
            raise CryptoError(f"缺少 AnimeStudio 源文件：{path}")

    crypto_source = crypto_cs.read_text(encoding="utf-8", errors="replace")
    aes_source = aes_cs.read_text(encoding="utf-8", errors="replace")

    mr0k = {name: _parse_byte_array(crypto_source, name) for name in MR0K_ARRAYS}
    aes = {name: _parse_byte_array(aes_source, name) for name in AES_ARRAYS}

    if len(mr0k["Mr0kExpansionKey"]) != 176:
        raise CryptoError("Mr0kExpansionKey 长度不是 176（AES-128 十轮展开密钥）")
    if len(mr0k["Mr0kInitVector"]) != 16:
        raise CryptoError("Mr0kInitVector 长度不是 16")
    if len(mr0k["Mr0kBlockKey"]) != 1024:
        raise CryptoError("Mr0kBlockKey 长度不是 1024")
    if len(aes["ShiftRowsTableInv"]) != 16:
        raise CryptoError("ShiftRowsTableInv 长度不是 16")
    for name, table in aes.items():
        if len(table) != (16 if name == "ShiftRowsTableInv" else 256):
            raise CryptoError(f"AES 表 {name} 长度错误：{len(table)}")

    return Constants(
        expansion_key=mr0k["Mr0kExpansionKey"],
        init_vector=mr0k["Mr0kInitVector"],
        block_key=mr0k["Mr0kBlockKey"],
        shift_rows_inv=aes["ShiftRowsTableInv"],
        sbox_inv=aes["LookupSBoxInv"],
        g9=aes["LookupG9"],
        g11=aes["LookupG11"],
        g13=aes["LookupG13"],
        g14=aes["LookupG14"],
    )


def aes128_decrypt_block(block: bytes, round_keys: bytes, c: Constants) -> bytes:
    """单块 AES-128 解密（等价 AES.Decrypt，输入输出 16 字节）。"""
    if len(block) != 16:
        raise CryptoError(f"AES 输入块长度 {len(block)} != 16")
    if len(round_keys) != 176:
        raise CryptoError(f"轮密钥长度 {len(round_keys)} != 176")

    sbox = c.sbox_inv
    shift = c.shift_rows_inv
    g9, g11, g13, g14 = c.g9, c.g11, c.g13, c.g14

    state = [value ^ round_keys[index] for index, value in enumerate(block)]

    for round_index in range(9):
        state = [sbox[value] for value in state]
        mixed = [state[shift[index]] for index in range(16)]
        for offset in range(0, 16, 4):
            a0, a1, a2, a3 = mixed[offset : offset + 4]
            mixed[offset] = g14[a0] ^ g9[a3] ^ g13[a2] ^ g11[a1]
            mixed[offset + 1] = g14[a1] ^ g9[a0] ^ g13[a3] ^ g11[a2]
            mixed[offset + 2] = g14[a2] ^ g9[a1] ^ g13[a0] ^ g11[a3]
            mixed[offset + 3] = g14[a3] ^ g9[a2] ^ g13[a1] ^ g11[a0]
        base = (round_index + 1) * 16
        state = [value ^ round_keys[base + index] for index, value in enumerate(mixed)]

    state = [sbox[value] for value in state]
    mixed = [state[shift[index]] for index in range(16)]
    base = 10 * 16
    return bytes(value ^ round_keys[base + index] for index, value in enumerate(mixed))


def is_mr0k(data: bytes) -> bool:
    return data[:4] == MR0K_MAGIC


def decrypt_mr0k(data: bytes, c: Constants) -> bytes:
    """Mr0k 外壳解密，返回去掉 0x14 字节外壳后的 UnityFS 数据。

    结构（Mr0kUtils.Decrypt）：
      0x04..0x14  key1（SBox 查表后 AES 解密）
      0x74..0x84  key2（先与 InitVector 异或）
      0x84..0x94  key3（AES 解密）
      0x94..      前 min(0x400, 0x10*((len-0x94)>>7)) 字节用 seed ^ BlockKey 异或
      0x14..      最终返回的数据起点
    """
    if not is_mr0k(data):
        return data
    if len(data) < 0x94:
        raise CryptoError(f"Mr0k 数据长度 {len(data)} 小于 0x94")

    buffer = bytearray(data)
    key1 = bytearray(buffer[0x04:0x14])
    key2 = bytearray(buffer[0x74:0x84])
    key3 = bytearray(buffer[0x84:0x94])

    encrypted_block_size = min(0x10 * ((len(buffer) - 0x94) >> 7), 0x400)
    if encrypted_block_size < 0:
        raise CryptoError("Mr0k 加密块长度为负")

    for index in range(16):
        key2[index] ^= c.init_vector[index]

    key1 = bytearray(aes128_decrypt_block(bytes(key1), c.expansion_key, c))
    key3 = bytearray(aes128_decrypt_block(bytes(key3), c.expansion_key, c))
    for index in range(16):
        key1[index] ^= key3[index]
    buffer[0x84:0x94] = key1

    seed1 = int.from_bytes(key2, "little")
    seed2 = int.from_bytes(key3, "little")
    seed = (seed2 ^ seed1 ^ ((seed1 + len(buffer) - 20) & 0xFFFFFFFFFFFFFFFF)) & 0xFFFFFFFFFFFFFFFF
    seed_bytes = seed.to_bytes(8, "little")

    block_key = c.block_key
    for index in range(encrypted_block_size):
        buffer[0x94 + index] ^= seed_bytes[index % 8] ^ block_key[index % len(block_key)]

    return bytes(buffer[0x14:])
