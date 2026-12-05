#!/usr/bin/env python3
"""生成 `app/data/anim/bindings.json`：clip 曲线 → 官方状态节点路径的绑定表。

输入：
  - `app/data/anim/clips/*.json`   曲线（`path` 为节点层级，`attribute` 为属性名）
  - `assets/data/states/*.json`    官方状态节点树（`nodes[].path` 为完整层级）

判定：
  1. 对每条曲线的 `path`，在该状态的节点里做**后缀匹配**（clip 的 path 相对 prefab 根，
     state 的 path 含状态名前缀）。
  2. 命中最多的状态即归属状态；`coverage` = 命中曲线数 / 曲线总数。
  3. 无路径命中时按名字关键词回退（`via: "name"`），仍无则 `unbound`。

用法：
  python3 tool/gen_anim_bindings.py --check    # 只对比现有文件，不写盘
  python3 tool/gen_anim_bindings.py
"""

from __future__ import annotations

import argparse
import glob
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLIP_DIR = ROOT / "app" / "data" / "anim" / "clips"
STATE_DIR = ROOT / "assets" / "data" / "states"
OUT = ROOT / "app" / "data" / "anim" / "bindings.json"

# 人工确认过的绑定（曲线无路径、名字也无关键词可判时保留既有结论）
OVERRIDES = {
    "TarotBookSignLongPressNew": "reward",
}

# 名字 → 状态的回退关键词（无路径命中时使用）
# 顺序有意义：越具体的页面先匹配，`bookletPage` 这类泛词放最后。
NAME_HINTS = (
    ("wikiError", ("WikiError",)),
    ("wikiDialog", ("WikiDialog",)),
    ("bookletCover", ("BookletCover",)),
    ("mail", ("Mail",)),
    ("reward", ("Reward",)),
    ("talk", ("SPTalkPage", "DialogueSelect", "TalkPage", "Talk")),
    ("entrance", ("MainEntrance", "Entrance")),
    ("star", ("StarPanel", "StoryStar", "SymbolPanel", "Star")),
    ("catalog", ("RealMainPage", "MainPage", "CardLevelUp")),
    ("bookletPage", ("BookletCatalog", "BookletPage", "BookletBtn", "BookletTopBtn", "TemplatePage",
                     "GuideAction", "GuideBtnTypeRect", "TimelineInfoItem", "Booklet",
                     "VoiceLoop", "FinishText")),
)


def load_states() -> dict[str, list[str]]:
    out = {}
    for path in sorted(STATE_DIR.glob("*.json")):
        data = json.loads(path.read_text())
        out[data["state"]] = [n["path"] for n in data["nodes"]]
    return out


def match_path(curve_path: str, states: dict[str, list[str]]) -> list[tuple[str, str]]:
    hits = []
    for state, nodes in states.items():
        for node in nodes:
            if node == curve_path or node.endswith("/" + curve_path):
                hits.append((state, node))
    return hits


def state_by_name(name: str) -> str | None:
    for state, keys in NAME_HINTS:
        if any(k in name for k in keys):
            return state
    return None


def build() -> tuple[dict, dict]:
    states = load_states()
    clips = {}
    for path in sorted(CLIP_DIR.glob("*.json")):
        if path.name.startswith("_"):
            continue
        data = json.loads(path.read_text())
        clips[data["name"]] = data

    verdicts: dict[str, dict] = {}
    state_clips: dict[str, list[str]] = {s: [] for s in states}
    state_paths: dict[str, dict[str, list[str]]] = {s: {} for s in states}

    for name, clip in clips.items():
        curves = clip["curves"]
        curve_paths = [c["path"] for c in curves if c.get("path")]
        uniq = sorted(set(curve_paths))
        if not curves:
            verdicts[name] = {"verdict": "unbound", "reason": "no curves"}
            continue
        if not uniq:
            state = state_by_name(name)
            if state:
                verdicts[name] = {"verdict": "bound", "via": "name", "state": state,
                                  "coverage": 0.0}
                state_clips[state].append(name)
            else:
                verdicts[name] = {"verdict": "unbound", "reason": "no non-root curve paths"}
            continue

        votes: dict[str, int] = {}
        node_hits: dict[str, list[str]] = {}
        matched_curves = 0
        for cpath in uniq:
            hits = match_path(cpath, states)
            if hits:
                matched_curves += sum(1 for c in curve_paths if c == cpath)
                for state, node in hits:
                    votes[state] = votes.get(state, 0) + 1
                    node_hits.setdefault(state, []).append(node)

        # 名字是官方 clip 命名（含目标页面），比后缀匹配可靠：先按名字定状态，
        # 再用该状态内的节点算 coverage，避免节点多的状态（catalog 456 个）抢绑。
        named = OVERRIDES.get(name) or state_by_name(name)
        if named:
            local = [cpath for cpath in uniq
                     if any(n == cpath or n.endswith("/" + cpath) for n in states[named])]
            local_curves = sum(1 for c in curve_paths if c in set(local))
            coverage = round(local_curves / len(curves), 3)
            verdicts[name] = {"verdict": "bound",
                              "via": "paths" if local else "name",
                              "state": named, "coverage": coverage}
            state_clips[named].append(name)
            rel = sorted({n[len(named) + 1:] if n.startswith(named + "/") else n
                          for n in states[named]
                          for cpath in local
                          if n == cpath or n.endswith("/" + cpath)})
            for node in rel:
                state_paths[named].setdefault(node, []).append(name)
            continue

        if votes:
            ranked = sorted(votes.items(), key=lambda kv: -kv[1])
            state = ranked[0][0]
            ambiguous = len([1 for _, v in ranked if v == ranked[0][1]]) > 1
            coverage = round(matched_curves / len(curves), 3)
            verdicts[name] = {
                "verdict": "bound",
                "via": "paths",
                "state": state,
                "coverage": coverage,
            }
            if ambiguous:
                verdicts[name]["ambiguous"] = [s for s, v in ranked if v == ranked[0][1]]
            state_clips[state].append(name)
            rel = sorted({n[len(state) + 1:] if n.startswith(state + "/") else n
                          for n in node_hits.get(state, [])})
            for node in rel:
                state_paths[state].setdefault(node, []).append(name)
            continue

        state = OVERRIDES.get(name) or state_by_name(name)
        if state:
            verdicts[name] = {"verdict": "bound", "via": "name", "state": state,
                              "coverage": 0.0}
            state_clips[state].append(name)
        else:
            verdicts[name] = {"verdict": "unbound", "reason": "root-only curve paths"}

    bound = [v for v in verdicts.values() if v["verdict"] == "bound"]
    doc = {
        "schema": "amphoreus/anim-bindings@1",
        "generatedFrom": "app/data/anim/clips/*.json + assets/data/states/*.json",
        "totalClips": len(verdicts),
        "bound": len(bound),
        "unbound": sum(1 for v in verdicts.values() if v["verdict"] == "unbound"),
        "ambiguous": sum(1 for v in verdicts.values() if v.get("ambiguous")),
        "measured": sum(1 for v in bound if v.get("via") == "paths"),
        "inferred": sum(1 for v in bound if v.get("via") == "name"),
        "states": {
            s: {"clips": sorted(state_clips[s]),
                "paths": {k: sorted(set(v)) for k, v in sorted(state_paths[s].items())}}
            for s in states
        },
        "clips": dict(sorted(verdicts.items())),
    }
    return doc, verdicts


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="只对比，不写盘")
    args = ap.parse_args()

    doc, verdicts = build()
    old = json.loads(OUT.read_text()) if OUT.exists() else {}
    old_clips = old.get("clips", {})

    same = diff = 0
    regressions = []
    for name, v in verdicts.items():
        prev = old_clips.get(name)
        if prev is None:
            continue
        if prev.get("verdict") == v["verdict"] and prev.get("state") == v.get("state"):
            same += 1
        else:
            diff += 1
            if prev.get("verdict") == "bound" and v["verdict"] != "bound":
                regressions.append((name, prev, v))

    print(f"clips={doc['totalClips']} bound={doc['bound']} unbound={doc['unbound']} "
          f"measured={doc['measured']} inferred={doc['inferred']} ambiguous={doc['ambiguous']}")
    print(f"existing {len(old_clips)} entries: same={same} diff={diff} regressions={len(regressions)}")
    for name, prev, v in regressions[:8]:
        print(f"  REGRESS {name}: {prev.get('state')} -> {v}")

    if args.check:
        return 0
    OUT.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n")
    print(f"wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
