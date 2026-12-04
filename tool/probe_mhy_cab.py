#!/usr/bin/env python3
"""读取 HSR `CAB-*`（SerializedFile）的**元数据层**：type 表 + object 表。

背景（2026-12-04 探明）：
- 官方 CAB 的前 16 字节用**大端**写（`metadata_size / file_size / version / data_offset`），
  其后是 `m_Endianess(1B) + m_Reserved(3B)`，HSR 恒为 0 → **元数据其余部分是小端**。
  这也解释了 UnityPy 与 AssetRipper 都报 `read_str out of bounds`：它们按大端继续读。
- `unityVersion` 是 `"2019.4.34f1\\n2"`（miHoYo 在版本串后追加 `\\n2`），终止符仍是 0x00。
- object 表能完整解析：`pathID / byteStart / byteSize / typeID`，且
  `data_offset + Σ byteSize == file_size` 可以逐条校验。
- **对象数据区不是明文**：起点可见 LZ4E 式的 token 流（`19 7a 63 30 30 37 40 00 …`），
  需 UnityCN `Index/Sub` 表才能解码；`DecryptBufferUtils.MhySecurityDecryptBuffer`
  只做去密一层，之后仍未还原成 SerializedFile 明文。元数据层不受影响。

用法：
  python3 tool/probe_mhy_cab.py CAB-xxxx [CAB-yyyy ...] [--json]
输出：每个 CAB 的 header、type 列表（classID）、object 列表（pathID/byteStart/byteSize/typeID）。
"""

from __future__ import annotations

import argparse
import json
import struct
import sys
from pathlib import Path

# SerializedFileFormatVersion 里用到的档位
V_UNKNOWN_6 = 6
V_UNKNOWN_7 = 7
V_UNKNOWN_9 = 9
V_HAS_SCRIPT_TYPE_INDEX = 11
V_HAS_TYPE_TREE_HASHES = 12
V_UNKNOWN_14 = 14
V_REFACTOR_TYPE_DATA = 16
V_REFACTORED_CLASS_ID = 17
V_SUPPORTS_REF_OBJECT = 20
V_LARGE_FILES_SUPPORT = 22


class CabError(RuntimeError):
    pass


def _read_cstr(data: bytes, pos: int) -> tuple[str, int]:
    end = data.index(b"\x00", pos)
    return data[pos:end].decode("utf-8", "replace"), end + 1


def parse_cab(path: str | Path) -> dict:
    data = Path(path).read_bytes()
    if len(data) < 20:
        raise CabError(f"{path} 太短：{len(data)} 字节")
    meta_size, file_size, version, data_offset = struct.unpack_from(">IIII", data, 0)
    pos = 16
    endian_byte = data[pos]
    reserved = data[pos + 1:pos + 4]
    pos += 4
    little = endian_byte == 0
    e = "<" if little else ">"

    if version >= V_LARGE_FILES_SUPPORT:
        meta_size, = struct.unpack_from(e + "I", data, pos)
        pos += 4
        file_size, = struct.unpack_from(e + "q", data, pos)
        pos += 8
        data_offset, = struct.unpack_from(e + "q", data, pos)
        pos += 8 + 8

    unity_version, pos = _read_cstr(data, pos)
    platform, = struct.unpack_from(e + "i", data, pos)
    pos += 4
    enable_type_tree = data[pos]
    pos += 1

    type_count, = struct.unpack_from(e + "i", data, pos)
    pos += 4
    types: list[dict] = []
    for _ in range(type_count):
        class_id, = struct.unpack_from(e + "i", data, pos)
        pos += 4
        stripped = 0
        if version >= V_REFACTORED_CLASS_ID:
            stripped = data[pos]
            pos += 1
        if version >= V_REFACTOR_TYPE_DATA:
            pos += 2
        if version >= V_HAS_TYPE_TREE_HASHES:
            if version >= V_REFACTORED_CLASS_ID and class_id == 114:
                pos += 16
            pos += 16
        types.append({"classID": class_id, "stripped": stripped})

    object_count, = struct.unpack_from(e + "i", data, pos)
    pos += 4
    objects: list[dict] = []
    for _ in range(object_count):
        if version >= V_UNKNOWN_14:
            pos = (pos + 3) & ~3
            path_id, = struct.unpack_from(e + "q", data, pos)
            pos += 8
        else:
            path_id, = struct.unpack_from(e + "i", data, pos)
            pos += 4
        if version >= V_LARGE_FILES_SUPPORT:
            byte_start, = struct.unpack_from(e + "q", data, pos)
            pos += 8
        else:
            byte_start, = struct.unpack_from(e + "I", data, pos)
            pos += 4
        byte_size, = struct.unpack_from(e + "I", data, pos)
        pos += 4
        type_id, = struct.unpack_from(e + "i", data, pos)
        pos += 4
        absolute = byte_start + data_offset
        type_class = types[type_id]["classID"] if 0 <= type_id < len(types) else None
        preview = data[absolute:absolute + 16]
        objects.append({
            "pathID": path_id,
            "byteStart": absolute,
            "byteSize": byte_size,
            "typeID": type_id,
            "classID": type_class,
            "dataHead": preview.hex(" "),
        })

    covered = sum(o["byteSize"] for o in objects)
    return {
        "file": str(path),
        "size": len(data),
        "header": {
            "metadataSize": meta_size,
            "fileSize": file_size,
            "version": version,
            "dataOffset": data_offset,
            "endianess": endian_byte,
            "reserved": reserved.hex(),
        },
        "unityVersion": unity_version,
        "platform": platform,
        "enableTypeTree": bool(enable_type_tree),
        "types": types,
        "objects": objects,
        "objectBytes": covered,
        "objectBytesMatch": covered + data_offset <= file_size,
        "metadataHeadPos": pos,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("cabs", nargs="+")
    ap.add_argument("--json", action="store_true", help="输出 JSON 而不是可读摘要")
    args = ap.parse_args()

    results = []
    failed = 0
    for path in args.cabs:
        try:
            info = parse_cab(path)
        except (CabError, struct.error, ValueError) as exc:
            print(f"FAIL {path}: {type(exc).__name__}: {exc}", file=sys.stderr)
            failed += 1
            continue
        results.append(info)
        if not args.json:
            h = info["header"]
            print(f"{info['file']}  size={info['size']} ver={h['version']} unity={info['unityVersion']!r} "
                  f"platform={info['platform']} typeTree={info['enableTypeTree']}")
            print(f"  types={[t['classID'] for t in info['types']]} objects={len(info['objects'])} "
                  f"objectBytes={info['objectBytes']} match={info['objectBytesMatch']}")
            for obj in info["objects"]:
                print(f"    pathID={obj['pathID']:<22} start={obj['byteStart']:<8} size={obj['byteSize']:<8} "
                      f"class={obj['classID']} head={obj['dataHead']}")
    if args.json:
        print(json.dumps(results, ensure_ascii=False, indent=2))
    return 1 if failed and not results else 0


if __name__ == "__main__":
    raise SystemExit(main())
