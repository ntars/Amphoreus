#!/usr/bin/env python3
"""Generate official animation-clip → state/node bindings.

The AnimationClips exported from the game carry their real transform paths
(`Outside/PageInfo`, `Root/PanelContent/...`). The 10 state dumps carry the same
paths. So a clip belongs to a state when the state contains nodes for the clip's
curve paths — measured as a coverage fraction, not a guess.

Rules (deliberately conservative, ambiguous clips are left unbound instead of
silently mis-assigned):

  bound      coverage == 1.0 and at least 2 non-root paths
             OR coverage >= 0.6 and at least 3 non-root paths
  ambiguous  several states tie on the best coverage
  unbound    best coverage below the threshold (button-state clips
             Normal/Pressed/Highlighted... have no state-level owner)

Ambiguous/unbound clips then get a second, weaker pass: an explicit
name → state table (models/ 里的状态名与官方 clip 名一一对应). Those bindings are
recorded with `via: "name"` so the report never confuses inference with measurement.

Output: app/data/anim/bindings.json
"""
from __future__ import annotations

import glob
import json
import os
import sys

PROJ = "/Users/ntars/Documents/Github/Amphoreus"
OUT = os.path.join(PROJ, "app/data/anim/bindings.json")


def load_state_paths() -> dict[str, set[str]]:
    states: dict[str, set[str]] = {}
    for path in sorted(glob.glob(os.path.join(PROJ, "assets/data/states/*.json"))):
        state = os.path.basename(path)[:-5]
        seen: set[str] = set()
        with open(path, encoding="utf-8") as fh:
            doc = json.load(fh)

        def walk(node) -> None:
            if isinstance(node, dict):
                p = node.get("path")
                if isinstance(p, str):
                    seen.add(p)
                for v in node.values():
                    walk(v)
            elif isinstance(node, list):
                for v in node:
                    walk(v)

        walk(doc)
        states[state] = seen
    return states


def load_clips() -> dict[str, dict]:
    clips: dict[str, dict] = {}
    for path in sorted(glob.glob(os.path.join(PROJ, "app/data/anim/clips/*.json"))):
        name = os.path.basename(path)[:-5]
        if name.startswith("_"):
            continue
        with open(path, encoding="utf-8") as fh:
            clips[name] = json.load(fh)
    return clips


# 官方 clip 名 → 状态的命名对照。只在路径覆盖不足时作为二级证据使用。
NAME_TABLE = (
    ("TBBookletCoverPageContent_", "bookletCover"),
    ("TBBookletCatalogContent_", "bookletPage"),
    ("TarotBookBooklet", "bookletPage"),
    ("TarotBookStarPanel", "star"),
    ("TarotBookMailHint", "mail"),
    ("TarotBookStoryStar", "star"),
    ("TarotBookSignLongPress", "reward"),
    ("TarotBookRealMainPage", "catalog"),
)


def by_name(clip_name: str) -> str | None:
    for prefix, state in NAME_TABLE:
        if clip_name.startswith(prefix):
            return state
    return None


def coverage(curve_paths: set[str], state_paths: set[str]) -> list[str]:
    hit = []
    for cp in curve_paths:
        needle = "/" + cp
        for sp in state_paths:
            if sp == cp or sp.endswith(needle):
                hit.append(cp)
                break
    return hit


def main() -> int:
    states = load_state_paths()
    clips = load_clips()

    by_state: dict[str, dict[str, list[str]]] = {s: {} for s in states}
    report: dict[str, dict] = {}
    unbound: list[str] = []
    ambiguous: list[str] = []
    bound_via_name: list[str] = []

    for name, clip in clips.items():
        curve_paths = {c["path"] for c in clip.get("curves", []) if c.get("path")}
        non_root = {p for p in curve_paths if "/" in p}
        if not non_root:
            guess = by_name(name)
            if guess is not None:
                by_state[guess].setdefault("__clips__", []).append(name)
                report[name] = {"verdict": "bound", "via": "name", "state": guess,
                                "coverage": None, "reason": "root-only curve paths"}
                bound_via_name.append(name)
            else:
                report[name] = {"verdict": "unbound", "reason": "no non-root curve paths"}
                unbound.append(name)
            continue

        scored = []
        for state, paths in states.items():
            hit = coverage(non_root, paths)
            scored.append((len(hit) / len(non_root), len(hit), state, hit))
        scored.sort(key=lambda r: (-r[0], -r[1], r[2]))

        best_frac, best_hits, best_state, best_hit = scored[0]
        ties = [s for s in scored if s[0] == best_frac and s[1] == best_hits]

        ok = (best_frac == 1.0 and best_hits >= 2) or (best_frac >= 0.6 and best_hits >= 3)
        if len(ties) > 1 and best_frac < 1.0:
            guess = by_name(name)
            if guess is not None:
                by_state[guess].setdefault("__clips__", []).append(name)
                report[name] = {"verdict": "bound", "via": "name", "state": guess,
                                "coverage": round(best_frac, 3)}
                bound_via_name.append(name)
                continue
            report[name] = {
                "verdict": "ambiguous",
                "reason": "tie between " + ", ".join(t[2] for t in ties[:4]),
                "coverage": round(best_frac, 3),
            }
            ambiguous.append(name)
            continue
        if not ok:
            guess = by_name(name)
            if guess is not None:
                by_state[guess].setdefault("__clips__", []).append(name)
                report[name] = {"verdict": "bound", "via": "name", "state": guess,
                                "coverage": round(best_frac, 3),
                                "reason": f"coverage {best_frac:.2f} ({best_hits}/{len(non_root)})"}
                bound_via_name.append(name)
                continue
            report[name] = {
                "verdict": "unbound",
                "reason": f"best coverage {best_frac:.2f} ({best_hits}/{len(non_root)}) in {best_state}",
            }
            unbound.append(name)
            continue

        by_state[best_state].setdefault("__clips__", []).append(name)
        for cp in best_hit:
            by_state[best_state].setdefault(cp, []).append(name)
        report[name] = {
            "verdict": "bound",
            "via": "paths",
            "state": best_state,
            "coverage": round(best_frac, 3),
            "paths": best_hits,
            "duration": clip.get("duration"),
            "loop": clip.get("loop", False),
        }

    bound = [n for n, r in report.items() if r["verdict"] == "bound"]
    doc = {
        "schema": "amphoreus/anim-bindings@1",
        "generatedFrom": "app/data/anim/clips/*.json + assets/data/states/*.json",
        "totalClips": len(clips),
        "bound": len(bound),
        "unbound": len(unbound),
        "ambiguous": len(ambiguous),
        "measured": len(bound) - len(bound_via_name),
        "inferred": len(bound_via_name),
        "states": {
            state: {
                "clips": sorted(set(paths.get("__clips__", []))),
                "paths": {
                    k: sorted(set(v)) for k, v in sorted(paths.items()) if k != "__clips__"
                },
            }
            for state, paths in sorted(by_state.items())
        },
        "clips": {n: report[n] for n in sorted(report)},
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=1, sort_keys=False)

    print(
        f"clips={len(clips)} bound={len(bound)} (measured={len(bound) - len(bound_via_name)}, "
        f"inferred={len(bound_via_name)}) unbound={len(unbound)} ambiguous={len(ambiguous)}"
    )
    for state in sorted(by_state):
        names = sorted(set(by_state[state].get("__clips__", [])))
        if names:
            print(f"  {state:14s} {len(names)} clips: {', '.join(names[:4])}{' …' if len(names) > 4 else ''}")
    if ambiguous:
        print("  ambiguous:", ", ".join(ambiguous))
    if unbound:
        print("  unbound:", ", ".join(unbound))
    return 0


if __name__ == "__main__":
    sys.exit(main())
