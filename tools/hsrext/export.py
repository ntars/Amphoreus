"""批量解包 CLI。

    python3 -m tools.hsrext.export \
        --list  /Users/ntars/Temp/amphoreus-src/data/ui-blocks.txt \
        --blocks-dir /Users/ntars/Temp/hsr-ui-extract-all/StarRailGame-full/StarRail_Data/StreamingAssets/Asb/Windows \
        --out /tmp/amp-smoke \
        --anime-studio-src /Users/ntars/Temp/hsr-ui-extract-all/AnimeStudio-src-35036 \
        --oodle-lib tools/hsrext/libooz.dylib \
        --jobs 1 --limit 1

产物：
    <out>/<block>/bundle-NNNN-0xOFFSET/<节点路径>     CAB 树
    <out>/<block>/manifest.json                       该 block 的清单（含 bundles / nodes）
    <out>/manifest.json                               全部 block 的汇总
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import asdict
from pathlib import Path

if __package__ in (None, ""):  # 支持 python3 tools/hsrext/export.py 直跑
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
    from tools.hsrext.bundle import BundleError, parse_container, safe_relative_path
    from tools.hsrext.crypto import CryptoError, load_constants
    from tools.hsrext.oodle import Oodle, OodleError
else:
    from .bundle import BundleError, parse_container, safe_relative_path
    from .crypto import CryptoError, load_constants
    from .oodle import Oodle, OodleError

BLOCK_SUFFIX = ".block"


def read_block_list(list_path: Path) -> list[str]:
    names: list[str] = []
    for line in list_path.read_text(encoding="utf-8", errors="replace").splitlines():
        name = line.strip()
        if name and not name.startswith("#") and name not in names:
            names.append(name)
    return names


def extract_one(
    block_name: str,
    blocks_dir: Path,
    out_dir: Path,
    oodle: Oodle,
    constants,
    quiet: bool = False,
) -> dict:
    """解一个 block 到一个输出目录，返回该 block 的 manifest。"""
    block_path = blocks_dir / block_name
    if not block_path.is_file():
        raise BundleError(f"block 不存在：{block_path}")

    started = time.perf_counter()
    source = block_path.read_bytes()
    bundles = parse_container(source, oodle, constants)

    stem = block_name[: -len(BLOCK_SUFFIX)] if block_name.endswith(BLOCK_SUFFIX) else block_name
    target = out_dir / stem
    target.mkdir(parents=True, exist_ok=True)

    entries: list[dict] = []
    warnings: list[str] = []
    node_total = 0
    file_total = 0
    for index, bundle in enumerate(bundles):
        bundle_dir = target / f"bundle-{index:04d}-0x{bundle.offset:08x}"
        bundle_dir.mkdir(parents=True, exist_ok=True)
        files = bundle.files()
        warnings.extend(bundle.warnings)
        for path, content in files:
            destination = bundle_dir / safe_relative_path(path)
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(content)
        node_total += len(bundle.nodes)
        file_total += len(files)
        entries.append(
            {
                "offset": bundle.offset,
                "size": bundle.size,
                "flags": bundle.flags,
                "compression": bundle.compression_name,
                "blocks": [asdict(block) for block in bundle.blocks],
                "nodeCount": len(bundle.nodes),
                "fileCount": len(files),
                "files": [path for path, _ in files],
            }
        )

    elapsed = time.perf_counter() - started
    manifest = {
        "sourceBlock": str(block_path),
        "sourceBytes": len(source),
        "consumedBytes": sum(entry["size"] for entry in entries),
        "bundles": len(bundles),
        "nodes": node_total,
        "files": file_total,
        "elapsedSeconds": round(elapsed, 3),
        "warnings": warnings,
        "bundleList": entries,
    }
    (target / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    if not quiet:
        print(
            f"{stem} bundles={len(bundles)} nodes={node_total} files={file_total} "
            f"{elapsed:.2f}s warnings={len(warnings)}",
            flush=True,
        )
    return manifest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="hsrext.export", description="HSR ENCR block 解包")
    parser.add_argument("--list", type=Path, required=True, help="block 清单（每行一个文件名）")
    parser.add_argument("--blocks-dir", type=Path, required=True, help="Asb/Windows 目录")
    parser.add_argument("--out", type=Path, required=True, help="输出目录")
    parser.add_argument("--anime-studio-src", type=Path, required=True, help="AnimeStudio 源码（只读常量）")
    parser.add_argument("--oodle-lib", type=Path, required=True, help="libooz.dylib")
    parser.add_argument("--jobs", type=int, default=1, help="并行 block 数（解压本身串行）")
    parser.add_argument("--limit", type=int, default=0, help="只解前 N 个（0 = 全部）")
    parser.add_argument("--allow-missing", action="store_true", help="清单里缺失的 block 跳过而不失败")
    args = parser.parse_args(argv)

    if not args.list.is_file():
        print(f"清单不存在：{args.list}", file=sys.stderr)
        return 2
    if not args.blocks_dir.is_dir():
        print(f"block 目录不存在：{args.blocks_dir}", file=sys.stderr)
        return 2

    try:
        constants = load_constants(args.anime_studio_src)
        oodle = Oodle(args.oodle_lib)
    except (CryptoError, OodleError) as exc:
        print(f"环境未就绪：{exc}", file=sys.stderr)
        return 2

    names = read_block_list(args.list)
    if args.limit > 0:
        names = names[: args.limit]
    if not names:
        print("清单为空", file=sys.stderr)
        return 2

    args.out.mkdir(parents=True, exist_ok=True)
    started = time.perf_counter()
    summaries: list[dict] = []
    failures: list[dict] = []

    def run(name: str) -> dict | None:
        try:
            return extract_one(name, args.blocks_dir, args.out, oodle, constants)
        except (BundleError, CryptoError, OodleError, OSError) as exc:
            failures.append({"block": name, "error": f"{type(exc).__name__}: {exc}"})
            print(f"FAIL {name}: {exc}", file=sys.stderr, flush=True)
            return None

    if args.jobs > 1:
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            results = list(pool.map(run, names))
    else:
        results = [run(name) for name in names]

    for result in results:
        if result is not None:
            summaries.append(result)

    total_nodes = sum(item["nodes"] for item in summaries)
    report = {
        "list": str(args.list),
        "blocksDir": str(args.blocks_dir),
        "animeStudioSrc": str(args.anime_studio_src),
        "oodleLibrary": str(args.oodle_lib),
        "requestedBlocks": len(names),
        "extractedBlocks": len(summaries),
        "failedBlocks": len(failures),
        "bundles": sum(item["bundles"] for item in summaries),
        "nodes": total_nodes,
        "files": sum(item["files"] for item in summaries),
        "elapsedSeconds": round(time.perf_counter() - started, 3),
        "failures": failures,
        "blockList": [
            {
                "block": Path(item["sourceBlock"]).name,
                "bundles": item["bundles"],
                "nodes": item["nodes"],
                "files": item["files"],
            }
            for item in summaries
        ],
    }
    (args.out / "manifest.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(
        f"完成：{len(summaries)}/{len(names)} blocks，bundles={report['bundles']} "
        f"nodes={total_nodes} files={report['files']}",
        flush=True,
    )

    if failures and not args.allow_missing:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
