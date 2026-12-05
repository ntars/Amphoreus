#!/usr/bin/env python3
"""从官方 `CAB-*` 直接导出 `AnimationClip`（classID 74）的**未压缩曲线**。

为什么不用 UnityPy：这批 clip 所在的 CAB 没有内嵌 type tree，UnityPy/AssetRipper 都读不了；
但它们的**对象数据是明文**（实测 1122/1132 可读），配合反编译得到的字段顺序即可直读。

字段顺序（AssetRipper `AnimationClip.Read` + `Curves/*.Read`，Unity 2019.4 Release）：

```
m_Name(aligned)
m_Legacy bool | m_Compressed bool | m_UseHighQualityCurve bool | align4
RotationCurves          vector<QuaternionCurve>
CompressedRotationCurves vector<CompressedAnimationCurve>
EulerCurves             vector<Vector3Curve>
PositionCurves          vector<Vector3Curve>
ScaleCurves             vector<Vector3Curve>
FloatCurves             vector<FloatCurve>
PPtrCurves              vector<PPtrCurve>
m_SampleRate f32 | m_WrapMode i32 | m_Bounds(center f32×3, extent f32×3)
m_MuscleClipSize u32 → 其后紧跟 ClipMuscleConstant（按该字节数可整体跳过）
```

每条 `FloatCurve` / `Vector3Curve` / `QuaternionCurve` 的尾部固定 **20 字节**：

```
AnimationCurve(ref) | Attribute(string) | Path(string) | ClassID i32 | Script{fileID i32, pathID i64}
```

`AnimationCurve` = `count u32` + `count × Keyframe(28B: time,value,inSlope,outSlope,weightedMode,inWeight,outWeight)`
+ `preInfinity i32, postInfinity i32, rotationOrder i32`。
`Vector3Curve` 的 Keyframe 是 4 个 float 值字段（value 变成 x/y/z）→ 实际 3 条 value 交错，见 `parse_vector3_curve`。

用法：
  python3 tool/export_mhy_clip.py --name TarotBookBookletBtn_FadeIn [--index /tmp/clip_index.json]
  python3 tool/export_mhy_clip.py --cab CAB-xxx --out build/clips
"""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tool.probe_mhy_cab import parse_cab  # noqa: E402

KEYFRAME_SIZE = 28
CURVE_TAIL = 20


def read_str(data: bytes, pos: int) -> tuple[str, int]:
    length, = struct.unpack_from("<i", data, pos)
    pos += 4
    if length < 0 or length > 1 << 18:
        raise ValueError(f"字符串长度异常 {length} @0x{pos - 4:x}")
    text = data[pos:pos + length].decode("utf-8", "replace")
    return text, (pos + length + 3) & ~3


def read_anim_curve(data: bytes, pos: int) -> tuple[dict, int]:
    count, = struct.unpack_from("<i", data, pos)
    pos += 4
    if not 0 <= count <= 4096:
        raise ValueError(f"关键帧数量异常 {count} @0x{pos - 4:x}")
    keys = []
    for _ in range(count):
        time, value, in_slope, out_slope, weighted_mode, in_weight, out_weight = struct.unpack_from(
            "<fffffif", data, pos)
        pos += KEYFRAME_SIZE
        keys.append({"t": round(time, 6), "v": round(value, 6),
                     "inSlope": round(in_slope, 6), "outSlope": round(out_slope, 6),
                     "weightedMode": weighted_mode,
                     "inWeight": round(in_weight, 6), "outWeight": round(out_weight, 6)})
    pre, post, rot = struct.unpack_from("<iii", data, pos)
    pos += 12
    return {"keys": keys, "preInfinity": pre, "postInfinity": post, "rotationOrder": rot}, pos


def read_curve_floats(data: bytes, pos: int, dims: int) -> tuple[dict, int]:
    """Vector3/Quaternion 曲线：每个关键帧是 time + dims 个 float + 3 个斜率 float 各 dims 份。"""
    count, = struct.unpack_from("<i", data, pos)
    pos += 4
    if not 0 <= count <= 4096:
        raise ValueError(f"关键帧数量异常 {count} @0x{pos - 4:x}")
    keys = []
    # time + value(dims) + inSlope(dims) + outSlope(dims)（Vector3/Quaternion 曲线的 stride 仍未定死，
    # 见 STATUS.md「已知限制」；解析结果会被下方 sanity 校验拦下，不产出脏数据）
    stride = 4 + 4 * dims * 3
    for _ in range(count):
        time, = struct.unpack_from("<f", data, pos)
        base = pos + 4
        value = struct.unpack_from(f"<{dims}f", data, base)
        in_slope = struct.unpack_from(f"<{dims}f", data, base + 4 * dims)
        out_slope = struct.unpack_from(f"<{dims}f", data, base + 8 * dims)
        pos += stride
        keys.append({"t": round(time, 6),
                     "v": [round(x, 6) for x in value],
                     "inSlope": [round(x, 6) for x in in_slope],
                     "outSlope": [round(x, 6) for x in out_slope]})
    pre, post = struct.unpack_from("<ii", data, pos)
    pos += 8
    return {"keys": keys, "preInfinity": pre, "postInfinity": post}, pos


def read_curve_tail(data: bytes, pos: int) -> tuple[dict, int]:
    # 实测顺序：第一个字符串是属性名（`m_Alpha` 等），第二个是节点层级路径（常为空 = 根节点）。
    # 与 AR 的 `FloatCurve.Read`（先 Attribute 后 Path）一致。
    attribute, pos = read_str(data, pos)
    path, pos = read_str(data, pos)
    class_id, = struct.unpack_from("<i", data, pos)
    pos += 4
    file_id, path_id = struct.unpack_from("<iq", data, pos)
    pos += 12
    return {"attribute": attribute, "path": path, "classID": class_id,
            "script": {"fileID": file_id, "pathID": path_id}}, pos


def parse_clip(data: bytes, start: int) -> dict:
    pos = start
    name, pos = read_str(data, pos)
    legacy, compressed, high_quality = data[pos], data[pos + 1], data[pos + 2]
    pos = (pos + 3 + 3) & ~3
    result = {"name": name, "legacy": bool(legacy), "compressed": bool(compressed),
              "useHighQualityCurve": bool(high_quality),
              "rotationCurves": [], "compressedRotationCurves": [], "eulerCurves": [],
              "positionCurves": [], "scaleCurves": [], "floatCurves": []}

    for field, dims in (("rotationCurves", 4), ("compressedRotationCurves", 0),
                        ("eulerCurves", 3), ("positionCurves", 3),
                        ("scaleCurves", 3), ("floatCurves", 1)):
        count, = struct.unpack_from("<i", data, pos)
        pos += 4
        if count:
            if dims == 0:
                raise NotImplementedError(f"{name}: 压缩旋转曲线尚不支持（count={count}）")
            for _ in range(count):
                if dims == 1:
                    curve, pos = read_anim_curve(data, pos)
                else:
                    curve, pos = read_curve_floats(data, pos, dims)
                tail, pos = read_curve_tail(data, pos)
                curve.update(tail)
                result[field].append(curve)

    pos += 4  # 曲线数组之后固定多 4 字节，跳过才能对齐 m_SampleRate（实测）
    sample_rate, wrap_mode = struct.unpack_from("<fi", data, pos)
    pos += 8
    center = struct.unpack_from("<3f", data, pos)
    pos += 12
    extent = struct.unpack_from("<3f", data, pos)
    pos += 12
    if not (0 < sample_rate <= 300):
        raise ValueError(f"{name}: m_SampleRate 异常 {sample_rate}")
    if not 0 <= wrap_mode <= 16:
        raise ValueError(f"{name}: m_WrapMode 异常 {wrap_mode}")
    result["sampleRate"] = round(sample_rate, 6)
    result["wrapMode"] = wrap_mode
    result["bounds"] = {"center": [round(x, 6) for x in center],
                        "extent": [round(x, 6) for x in extent]}
    result["parsedBytes"] = pos - start
    result["hasTradCurves"] = any(result[k] for k in
                                  ("rotationCurves", "eulerCurves", "positionCurves",
                                   "scaleCurves", "floatCurves"))
    return result


def clips_in_cab(cab_path: Path) -> list[tuple[str, int, int]]:
    info = parse_cab(cab_path)
    data = cab_path.read_bytes()
    out = []
    for obj in info["objects"]:
        if obj["classID"] != 74:
            continue
        try:
            name, _ = read_str(data, obj["byteStart"])
        except Exception:
            continue
        out.append((name, obj["byteStart"], obj["byteSize"]))
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cab")
    ap.add_argument("--dir")
    ap.add_argument("--name")
    ap.add_argument("--index", default="/tmp/clip_index.json")
    ap.add_argument("--out", default="build/clips")
    ap.add_argument("--limit", type=int, default=0)
    args = ap.parse_args()

    targets: list[tuple[str, str, int, int]] = []
    if args.index and Path(args.index).exists():
        index = json.loads(Path(args.index).read_text())
        for name, entry in index.items():
            if args.name and name != args.name:
                continue
            targets.append((name, entry["cab"], entry["start"], entry["size"]))
    elif args.cab:
        for name, start, size in clips_in_cab(Path(args.cab)):
            targets.append((name, args.cab, start, size))
    elif args.dir:
        for cab in sorted(Path(args.dir).rglob("CAB-*")):
            if cab.name.endswith(".resS"):
                continue
            for name, start, size in clips_in_cab(cab):
                targets.append((name, str(cab), start, size))
    if not targets:
        print("没有匹配的 clip", file=sys.stderr)
        return 2
    if args.limit:
        targets = targets[:args.limit]

    out_dir = Path(args.out)
    ok = fail = 0
    for name, cab, start, size in targets:
        try:
            clip = parse_clip(Path(cab).read_bytes(), start)
        except Exception as exc:
            print(f"fail {name!r}: {type(exc).__name__}: {exc}", file=sys.stderr)
            fail += 1
            continue
        raw = Path(cab).read_bytes()
        clip["source"] = {"cab": Path(cab).name, "byteStart": start, "byteSize": size,
                          "sha256": hashlib.sha256(raw[start:start + size]).hexdigest()}
        out_dir.mkdir(parents=True, exist_ok=True)
        (out_dir / f"{name}.json").write_text(json.dumps(clip, ensure_ascii=False, indent=1))
        counts = {k: len(clip[k]) for k in
                  ("rotationCurves", "eulerCurves", "positionCurves", "scaleCurves", "floatCurves")}
        print(f"clip {name} sampleRate={clip['sampleRate']} wrap={clip['wrapMode']} "
              f"curves={ {k: v for k, v in counts.items() if v} } bytes={clip['parsedBytes']}/{size}")
        ok += 1
    print(f"done exported={ok} failed={fail}")
    return 1 if fail and not ok else 0


if __name__ == "__main__":
    raise SystemExit(main())
