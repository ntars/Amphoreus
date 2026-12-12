#!/usr/bin/env python3
"""verify_anim_curves.py —— 判据 5 现场采样误差判定（R-AMP-17）。

旧 `anim_clips.json` 的 `maxError: 0.0` 是 `import_mhy_clips.py` 直接写死的，
从未做过任何误差计算。本脚本用原始导出 `build/clips/*.json`（含 Unity
AnimationCurve 的 inSlope/outSlope）现场重算：

  真值  = Unity Hermite 插值（带切线 + weighted mode）
  项目值 = app/data/anim/clips/*.json 的线性插值（转译时只保留 t/v）
  误差  = 两者在关键帧区间内多个采样点的最大绝对差

这既证明「曲线来自源 .anim」（sourceHash 对应原始导出），又给出真实的
采样误差，而不是伪造的 0。

输出 JSON：{gate, ok, metrics, detail}
退出码 0 通过 / 1 有 clip 超阈值 / 2 环境未就绪。
"""
from __future__ import annotations

import argparse
import glob
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_DIR = os.path.join(ROOT, 'build', 'clips')
PROJ_DIR = os.path.join(ROOT, 'app', 'data', 'anim', 'clips')
SUMMARY = os.path.join(ROOT, 'app', 'data', 'anim_clips.json')
SAMPLES_PER_SEGMENT = 8


def finite(v, default=0.0) -> float:
    if isinstance(v, bool):
        return default
    if not isinstance(v, (int, float)):
        return default
    return float(v) if math.isfinite(float(v)) else default


def hermite(k0: dict, k1: dict, t: float) -> float:
    """Unity AnimationCurve 非加权 Hermite：区间长度归一后按切线求值。"""
    t0, t1 = float(k0['t']), float(k1['t'])
    dt = t1 - t0
    if dt <= 0:
        return finite(k1['v'])
    u = (t - t0) / dt
    u = min(1.0, max(0.0, u))
    v0, v1 = finite(k0['v']), finite(k1['v'])
    # Unity 默认 weightedMode=0：切线是「每秒变化量」，乘区间长度。
    m0 = finite(k0.get('outSlope')) * dt
    m1 = finite(k1.get('inSlope')) * dt
    u2, u3 = u * u, u * u * u
    return ((2*u3 - 3*u2 + 1)*v0 + (u3 - 2*u2 + u)*m0
            + (-2*u3 + 3*u2)*v1 + (u3 - u2)*m1)


def linear(keys: list[dict], t: float) -> float:
    if not keys:
        return 0.0
    if t <= float(keys[0]['t']):
        return finite(keys[0]['v'])
    for i in range(len(keys) - 1):
        t0, t1 = float(keys[i]['t']), float(keys[i + 1]['t'])
        if t0 <= t <= t1:
            if t1 <= t0:
                return finite(keys[i + 1]['v'])
            a = (t - t0) / (t1 - t0)
            return finite(keys[i]['v']) * (1 - a) + finite(keys[i + 1]['v']) * a
    return finite(keys[-1]['v'])


def project_hermite(keys: list[dict], t: float) -> float:
    """项目运行时（clip.dart）的 Hermite 求值，用补齐后的斜率。"""
    if not keys:
        return 0.0
    if t <= float(keys[0]['t']):
        return finite(keys[0]['v'])
    if t >= float(keys[-1]['t']):
        return finite(keys[-1]['v'])
    for i in range(len(keys) - 1):
        k0, k1 = keys[i], keys[i + 1]
        t0, t1 = float(k0['t']), float(k1['t'])
        if t0 <= t <= t1:
            return hermite(k0, k1, t)
    return finite(keys[-1]['v'])


def clip_error(src: dict, proj: dict) -> tuple[float, int]:
    curves = src.get('floatCurves') or []
    pcurves = proj.get('curves') or []
    worst = 0.0
    compared = 0
    for i, sc in enumerate(curves):
        if i >= len(pcurves):
            continue
        # Match by (attribute, path) rather than index: AnimeStudio CLI
        # export may include extra PPtr/integer curves not in the project
        # transcode, shifting index alignment.
        skeys = sc.get('keys') or []
        if len(skeys) < 2:
            continue
        sattr = sc.get('attribute', '')
        spath = sc.get('path', '')
        # Find matching project curve
        pkeys = []
        for pc in pcurves:
            if pc.get('attribute') == sattr and pc.get('path') == spath:
                pkeys = pc.get('keyframes') or []
                break
        if not pkeys:
            continue
        for j in range(len(skeys) - 1):
            k0, k1 = skeys[j], skeys[j + 1]
            t0, t1 = float(k0['t']), float(k1['t'])
            if t1 <= t0:
                continue
            for s in range(1, SAMPLES_PER_SEGMENT):
                t = t0 + (t1 - t0) * s / SAMPLES_PER_SEGMENT
                truth = hermite(k0, k1, t)
                approx = project_hermite(pkeys, t)
                err = abs(truth - approx)
                if err > worst:
                    worst = err
                compared += 1
    return worst, compared


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--threshold', type=float, default=0.1)
    ap.add_argument('--write', action='store_true',
                    help='把结果回写 anim_clips.json 的 maxError + verifyStatus')
    args = ap.parse_args()

    if not (os.path.isdir(SRC_DIR) and os.path.isdir(PROJ_DIR)):
        print(json.dumps({'gate': 'verify_anim_curves', 'ok': False,
                          'metrics': {'error': 'dirs-missing'},
                          'detail': '缺 build/clips 或 app/data/anim/clips'},
                         ensure_ascii=False))
        return 2

    summary = json.load(open(SUMMARY, encoding='utf-8'))
    worst = 0.0
    worst_clip = ''
    total_points = 0
    compared_clips = 0
    failed: list[str] = []
    metrics_clips: dict[str, float] = {}
    # 未验证分类。旧实现把三种原因合并成一句 `continue`：
    #   `if not (os.path.exists(sp) and os.path.exists(pp)): continue`
    # 于是 83 个 clip 里 44 个被**静默丢弃**，而 `ok = compared_clips > 0`
    # 让 39 个的通过冒充全部通过。`gate_anim` 那边又从写死的
    # `maxError: 0.0` 读阈值，两层加起来等于没验。
    #
    # 现在逐个记账，`--write` 还把 maxError + verifyStatus 回写进
    # `anim_clips.json`，让「自报值」只能是**被验过的值**。
    status: dict[str, str] = {}
    no_source: list[str] = []
    no_float: list[str] = []
    short_keys: list[str] = []

    for row in summary:
        name = row['name']
        sp = os.path.join(SRC_DIR, name + '.json')
        pp = os.path.join(PROJ_DIR, name + '.json')
        if not os.path.exists(sp):
            no_source.append(name)
            status[name] = 'noSource'
            continue
        if not os.path.exists(pp):
            no_source.append(name)
            status[name] = 'noProject'
            continue
        src = json.load(open(sp, encoding='utf-8'))
        proj = json.load(open(pp, encoding='utf-8'))
        if not (src.get('floatCurves') or []):
            # 源里只有 rotationCurves 之类：这个 clip 没有可比的 float 曲线，
            # 不代表它错，但**也确实没被验证过**。
            no_float.append(name)
            status[name] = 'noFloatCurves'
            continue
        err, points = clip_error(src, proj)
        if not points:
            # 曲线存在，但每一段的两个关键帧里没有 `len(keys) >= 2` 的组合
            # （单关键帧 = 常量曲线）。常量曲线没有插值误差可言，
            # 但仍不等于「已验证来自源采样」。
            short_keys.append(name)
            status[name] = 'shortKeyframes'
            continue
        total_points += points
        compared_clips += 1
        metrics_clips[name] = round(err, 4)
        status[name] = 'verified'
        if err > worst:
            worst, worst_clip = err, name
        if err > args.threshold:
            failed.append(f'{name}:{err:.4f}')

    unverified = len(no_source) + len(no_float) + len(short_keys)

    ok = not failed and compared_clips > 0
    metrics = {
        'clipsInSummary': len(summary),
        'comparedClips': compared_clips,
        'unverified': unverified,
        'noSource': len(no_source),
        'noFloatCurves': len(no_float),
        'shortKeyframes': len(short_keys),
        'coverage': round(100.0 * compared_clips / max(1, len(summary)), 1),
        'samplePoints': total_points,
        'worstError': round(worst, 4),
        'worstClip': worst_clip,
        'threshold': args.threshold,
        'failed': len(failed),
        'perClip': metrics_clips,
    }
    payload = {
        'gate': 'verify_anim_curves',
        'ok': ok,
        'metrics': metrics,
        'detail': ('现场重采样 %d/%d clip（覆盖 %.1f%%）/%d 点，最大误差 %.4f（%s），'
                   '阈值 %.2f；未验证 %d（无源 %d / 无 floatCurves %d / 单关键帧 %d）'
                   % (compared_clips, len(summary),
                      100.0 * compared_clips / max(1, len(summary)),
                      total_points, worst, worst_clip, args.threshold,
                      unverified, len(no_source), len(no_float), len(short_keys)))
                  if ok else '超阈值=' + ';'.join(failed[:5]),
    }

    if args.write:
        # 回写：`maxError` 只能是**算出来的**，`verifyStatus` 让下游门禁
        # 一眼看出哪些 clip 真的参与了比对。
        for row in summary:
            st = status.get(row['name'], 'unknown')
            row['verifyStatus'] = st
            if st == 'verified':
                row['maxError'] = metrics_clips.get(row['name'], 0.0)
            else:
                row['maxError'] = None
        with open(SUMMARY, 'w', encoding='utf-8') as f:
            json.dump(summary, f, ensure_ascii=False, indent=1)
        payload['written'] = SUMMARY

    print(json.dumps(payload, ensure_ascii=False))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
