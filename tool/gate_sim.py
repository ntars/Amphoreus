#!/usr/bin/env python3
"""gate_sim —— 判据 8/9 的现场模拟确定性门禁（R-AMP-09/10）。

旧 `gate_seed.dart` 只是把 seed_vectors.json 的静态 ending 字符串拼起来算哈希，
**根本没跑模拟**；`--frozen` 分支更是 `ok:true checked-by-review` 恒真。
本门禁现场调用 `lib/sim/simulate.dart` 真实跑模拟，验证：

  1. 同种子跑 N 次结局哈希唯一（判据 8 / R-AMP-09，要求 100 次）
  2. 多组种子各跑 N 次，全部唯一（拒绝「撞库凑数」）
  3. 改倍速不改结局（R-AMP-10：倍速不参与 PRNG）
  4. 运行时无参数写入路径（R-AMP-10 静态扫描）

用法：
  python3 tool/gate_sim.py [--json] [--runs 100]

输出与 Dart 门禁一致 JSON。退出码 0 通过 / 1 失败 / 2 环境未就绪。
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def dart_runner() -> str:
    return os.environ.get('DART', 'dart')


def probe_script(ticks: int, seeds: list[str], runs: int, speed_probe: bool) -> str:
    """生成一个临时 Dart 脚本，现场跑模拟并输出 JSON。"""
    seed_literals = ', '.join(json.dumps(s, ensure_ascii=False) for s in seeds)
    return f'''
import 'dart:convert';
import 'dart:io';
import '{ROOT}/lib/sim/simulate.dart';
void main() {{
  const int ticks = {ticks};
  const int runs = {runs};
  final List<String> seeds = <String>[{seed_literals}];
  final Map<String, dynamic> out = <String, dynamic>{{}};
  for (final String seed in seeds) {{
    final List<String> endings = <String>[];
    for (int i = 0; i < runs; i++) {{
      endings.add(simulateEnding(seed, ticks));
    }}
    out[seed] = endings;
  }}
  // 倍速无关性：同一 (seed, ticks) 下 1x 与 100x 结局必须相同。
  out['_speed'] = <String, dynamic>{{
    'x1': simulateEndingAtSpeed(seeds.first, ticks, 1),
    'x100': simulateEndingAtSpeed(seeds.first, ticks, 100),
  }};
  stdout.writeln(jsonEncode(out));
}}
'''


def scan_no_param_writes() -> list[str]:
    """R-AMP-10：运行中不得有参数写入路径。

    静态扫描 lib/ 下的 `.dart`：不得出现 `setSeed` / `updateSeed` /
    对 `seed` 的赋值（声明/final/构造参数除外）。倍速参数 `speed` 允许。
    """
    hits: list[str] = []
    for path in glob.glob(os.path.join(ROOT, 'lib', '**', '*.dart'), recursive=True):
        if os.path.basename(path) == 'prng.dart':
            continue  # PRNG 内部状态可变，不是「运行参数」
        with open(path, encoding='utf-8') as fh:
            for lineno, line in enumerate(fh, 1):
                if re.search(r'\b(setSeed|updateSeed|changeSeed|setParams|updateParams)\b', line):
                    hits.append(f'{os.path.relpath(path, ROOT)}:{lineno}')
                # seed = ... 形式（排除 final/const/构造参数/注释）
                stripped = line.strip()
                if re.match(r'^seed\s*=', stripped) and '==' not in stripped:
                    hits.append(f'{os.path.relpath(path, ROOT)}:{lineno}')
    return hits


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--runs', type=int, default=100)
    ap.add_argument('--ticks', type=int, default=200)
    args = ap.parse_args()

    vectors_path = os.path.join(ROOT, 'app', 'data', 'seed_vectors.json')
    if not os.path.isfile(vectors_path):
        print(json.dumps({'gate': 'gate_sim', 'ok': False,
                          'metrics': {'error': 'vectors-missing'},
                          'detail': '缺 app/data/seed_vectors.json'}, ensure_ascii=False))
        return 2
    vectors = json.load(open(vectors_path, encoding='utf-8'))
    seeds = [v['seed'] for v in vectors if isinstance(v, dict) and v.get('seed')]
    declared_endings = {
        v['seed']: v.get('ending')
        for v in vectors if isinstance(v, dict) and v.get('seed')
    }

    script = probe_script(args.ticks, seeds, args.runs, True)
    with tempfile.NamedTemporaryFile('w', suffix='.dart', dir=os.path.join(ROOT, 'tool'),
                                     delete=False, encoding='utf-8') as fh:
        fh.write(script)
        tmp = fh.name
    try:
        proc = subprocess.run([dart_runner(), 'run', tmp],
                              cwd=ROOT, capture_output=True, text=True, timeout=300)
    finally:
        os.unlink(tmp)

    if proc.returncode != 0:
        print(json.dumps({'gate': 'gate_sim', 'ok': False,
                          'metrics': {'error': 'dart-failed', 'returncode': proc.returncode},
                          'detail': (proc.stderr or '')[-500:]}, ensure_ascii=False))
        return 2

    out = json.loads(proc.stdout.strip().splitlines()[-1])
    bad: list[str] = []
    hashes: dict[str, str] = {}
    for seed in seeds:
        endings = out.get(seed, [])
        uniq = set(endings)
        if not endings:
            bad.append(f'{seed}:no-endings')
            continue
        # 单次结局哈希稳定（不随 runs 变化），可写入 seed_vectors.json。
        h = hashlib.sha256(endings[0].encode()).hexdigest()[:16]
        hashes[seed] = h
        if len(endings) != args.runs or len(uniq) != 1:
            bad.append(f'{seed}:unique={len(uniq)}/{len(endings)}')
        # 现场模拟的真实结局必须与 seed_vectors.json 声明一致（反静态假数据）。
        declared = declared_endings.get(seed)
        if declared is not None and declared != h:
            bad.append(f'{seed}:ending-mismatch:file={declared}:live={h}')

    speed = out.get('_speed', {})
    speed_ok = speed.get('x1') == speed.get('x100')
    if not speed_ok:
        bad.append('speed-changes-ending')

    write_hits = scan_no_param_writes()
    if write_hits:
        bad.append('param-writes:' + ','.join(write_hits[:5]))

    # 多组种子结局哈希必须彼此不同（防「所有种子跑出同一结局」的伪确定性）。
    distinct = len(set(hashes.values()))
    if distinct < min(3, len(seeds)):
        bad.append(f'endings-not-distinct:{distinct}')

    ok = not bad
    metrics = {
        'seeds': len(seeds),
        'runs': args.runs,
        'ticks': args.ticks,
        'distinctEndings': distinct,
        'speedInvariant': speed_ok,
        'paramWritePaths': len(write_hits),
        'hashes': hashes,
        'failed': len(bad),
    }
    payload = {
        'gate': 'gate_sim',
        'ok': ok,
        'metrics': metrics,
        'detail': ('判据8/9 现场模拟：%d 种子 × %d 次同哈希，倍速无关，无参数写入路径'
                   % (len(seeds), args.runs)) if ok else '失败=' + '; '.join(bad),
    }
    print(json.dumps(payload, ensure_ascii=False))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
