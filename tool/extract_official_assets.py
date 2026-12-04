#!/usr/bin/env python3
"""Extract official HSR tarotbook assets (Texture2D / Sprite / AnimationClip) by pathId.

Names and identity come from assets/data/asset_index.json (container index built from
hsr_all_assets.sqlite3), so nothing is guessed from filenames. Output lands in
build/official_extract/{texture2d,sprite,clips}/.
"""
from __future__ import annotations

import json
import os
import re
import sys
from concurrent.futures import ProcessPoolExecutor

ROOT = "/Users/ntars/Temp/hsr-export-full"
PROJ = "/Users/ntars/Documents/Github/Amphoreus"
OUT = os.path.join(PROJ, "build", "official_extract")
TYPES = ("Texture2D", "Sprite", "AnimationClip")

SAFE = re.compile(r"[^0-9A-Za-z_.\-\u4e00-\u9fff]+")

_WANT: dict = {}


def safe(name: str) -> str:
    n = SAFE.sub("_", name).strip("_")
    return n or "unnamed"


def load_index():
    with open(os.path.join(PROJ, "assets/data/asset_index.json"), encoding="utf-8") as fh:
        idx = json.load(fh)
    want, blocks = {}, set()
    for a in idx["assets"]:
        if a["type"] not in TYPES:
            continue
        want.setdefault(a["pathId"], []).append(
            {"type": a["type"], "name": a["name"]}
        )
        blocks.add(a["block"].replace(".block", ""))
    return want, sorted(blocks)


def cab_paths(blocks):
    out = []
    for b in blocks:
        for sub in ("ui", "tarot"):
            p = os.path.join(ROOT, sub, b)
            if not os.path.isdir(p):
                continue
            for dp, _, fs in os.walk(p):
                for f in fs:
                    if f.startswith("CAB-") and not f.endswith(".resS"):
                        out.append(os.path.join(dp, f))
    return out


def _init(want):
    global _WANT
    _WANT = want


def work(cab):
    import UnityPy

    done, err = [], None
    try:
        env = UnityPy.load(cab)
    except Exception as exc:
        return done, f"load {os.path.basename(cab)}: {type(exc).__name__}: {exc}"

    for obj in env.objects:
        tname = obj.type.name
        if tname not in TYPES:
            continue
        hits = _WANT.get(obj.path_id)
        if not hits:
            continue
        for a in hits:
            if a["type"] == "AnimationClip":
                dst = os.path.join(OUT, "clips", safe(a["name"]) + ".json")
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                try:
                    payload = obj.read_typetree()
                except Exception:
                    payload = {"name": a["name"]}
                with open(dst, "w", encoding="utf-8") as fh:
                    json.dump(payload, fh, ensure_ascii=False)
                done.append(("clip", a["name"]))
                continue

            dst = os.path.join(OUT, a["type"].lower(), safe(a["name"]) + ".png")
            if os.path.exists(dst):
                done.append((a["type"], a["name"]))
                continue
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            try:
                data = obj.read()
                img = data.image
            except Exception as exc:
                err = f"img {os.path.basename(cab)}#{obj.path_id}: {type(exc).__name__}: {exc}"
                continue
            if img is None:
                continue
            img.save(dst)
            done.append((a["type"], a["name"]))
    return done, err


def main():
    want, blocks = load_index()
    cabs = cab_paths(blocks)
    total = sum(len(v) for v in want.values())
    print(f"indexed={total} kinds={ {t: sum(1 for v in want.values() for x in v if x['type']==t) for t in TYPES} }", flush=True)
    print(f"blocks={len(blocks)} cabs={len(cabs)}", flush=True)

    seen, errors = set(), []
    workers = max(2, (os.cpu_count() or 4))
    with ProcessPoolExecutor(max_workers=workers, initializer=_init, initargs=(want,)) as pool:
        for i, (done, err) in enumerate(pool.map(work, cabs, chunksize=4), 1):
            if err:
                errors.append(err)
            seen.update(done)
            if i % 400 == 0:
                print(f"  {i}/{len(cabs)} kinds={len(seen)} errors={len(errors)}", flush=True)

    print(f"DONE kinds={len(seen)}/{total} errors={len(errors)}", flush=True)
    for e in errors[:15]:
        print("  ERR", e, flush=True)

    report = {
        "indexed": total,
        "extracted": len(seen),
        "byType": {
            t: sum(1 for k in seen if k[0] == t) for t in TYPES
        },
        "errors": errors[:50],
    }
    with open(os.path.join(OUT, "report.json"), "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    print(json.dumps(report["byType"], ensure_ascii=False), flush=True)


if __name__ == "__main__":
    sys.exit(main())
