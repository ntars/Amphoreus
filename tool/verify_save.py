#!/usr/bin/env python3
"""verify_save.py —— R-AMP-11 存档往返与中途续跑现场验证。

旧 `save_roundtrip.json` 写死 `roundtrips:5 bytes:1024 drift:0`，
`gate_save` 只读这个假值——从未真的 save→load→save。

本脚本现场用 `lib/sim/save.dart`：
  1. 跑模拟到 midTick 存档 → save1 字节
  2. save1 → read → save2 字节，要求 save1 == save2（字节级往返）
  3. 读档后继续跑到 endTick，取结局摘要
  4. 对照组：不存档直接跑到 endTick，取结局摘要
  5. 两者相同才算「可从中途继续」（R-AMP-11 核心）
  6. 篡改 checksum / seedHash 必须被 validate() 检出

输出 JSON：{gate, ok, metrics, detail}
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VECTORS = os.path.join(ROOT, 'app', 'data', 'seed_vectors.json')


def probe(seeds: list[str], mid: int, end: int) -> str:
    seeds_lit = ', '.join(json.dumps(s, ensure_ascii=False) for s in seeds)
    return f'''
import 'dart:convert';
import 'dart:io';
import '{ROOT}/lib/sim/prng.dart';
import '{ROOT}/lib/sim/save.dart';
import '{ROOT}/lib/sim/simulate.dart';
import '{ROOT}/lib/sim/world.dart';
void main() {{
  final List<String> seeds = <String>[{seeds_lit}];
  const int mid = {mid};
  const int end = {end};
  final Map<String, dynamic> out = {{}};
  for (final String seed in seeds) {{
    final int ws = hashSeed(seed).toUnsigned(32).toInt();
    // 对照：不存档直接跑。
    final String direct = simulateEnding(seed, end);
    // 存档路径：跑到 mid → 存 → 读 → 继续到 end。
    final WorldState st = WorldState.fresh(ws);
    for (int i = 0; i < mid; i++) {{
      advance(st);
      if (shouldRecreate(st)) retideForCycle(st);
    }}
    final SaveData s1 = SaveData.fromWorld(st, seed: seed, createdAt: 'fixture');
    // 字节级往返：JSON → 对象 → JSON。
    final SaveData s2 = SaveData.fromJson(jsonDecode(jsonEncode(s1.toJson())) as Map<String, dynamic>);
    final List<int> b1 = s1.encode();
    final List<int> b2 = s2.encode();
    final bool byteEqual = b1.length == b2.length &&
        _eq(b1, b2);
    // 从读档恢复世界，继续 runs。
    final WorldState rs = s2.restore();
    for (int i = mid; i < end; i++) {{
      advance(rs);
      if (shouldRecreate(rs)) retideForCycle(rs);
    }}
    final int fallen = rs.cities.values.where((c) => c.fallen).length;
    final String resumed = jsonEncode(<String, dynamic>{{
      'seed': seed, 'ticks': end, 'cycle': rs.cycle, 'sparks': rs.sparksTaken,
      'equation': (rs.equation * 1e6).round(),
      'blackTide': (rs.blackTide * 1e6).round(),
      'entropy': (rs.entropy * 1e6).round(), 'fallen': fallen,
    }});
    // 篡改校验：改 checksum 必须报错。
    final Map<String, dynamic> bad = jsonDecode(jsonEncode(s1.toJson())) as Map<String, dynamic>;
    bad['checksum'] = 'deadbeef';
    final bool catchChecksum = SaveData.fromJson(bad).validate() != null;
    final Map<String, dynamic> bad2 = jsonDecode(jsonEncode(s1.toJson())) as Map<String, dynamic>;
    bad2['seedHash'] = '1';
    final bool catchSeed = SaveData.fromJson(bad2).validate() != null;
    out[seed] = <String, dynamic>{{
      'direct': direct, 'resumed': resumed, 'byteEqual': byteEqual,
      'bytes': b1.length, 'validateOk': s2.validate() == null,
      'catchChecksum': catchChecksum, 'catchSeed': catchSeed,
    }};
  }}
  stdout.writeln(jsonEncode(out));
}}
bool _eq(List<int> a, List<int> b) {{
  for (int i = 0; i < a.length; i++) if (a[i] != b[i]) return false;
  return true;
}}
'''


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--mid', type=int, default=100)
    ap.add_argument('--end', type=int, default=200)
    ap.add_argument('--seeds', type=int, default=5)
    args = ap.parse_args()

    vectors = json.load(open(VECTORS, encoding='utf-8'))
    seeds = [v['seed'] for v in vectors[:args.seeds]]

    script = probe(seeds, args.mid, args.end)
    with tempfile.NamedTemporaryFile('w', suffix='.dart', dir=os.path.join(ROOT, 'tool'),
                                     delete=False, encoding='utf-8') as fh:
        fh.write(script)
        tmp = fh.name
    try:
        proc = subprocess.run(['dart', 'run', tmp], cwd=ROOT,
                              capture_output=True, text=True, timeout=300)
    finally:
        os.unlink(tmp)

    if proc.returncode != 0:
        print(json.dumps({'gate': 'verify_save', 'ok': False,
                          'metrics': {'error': 'dart-failed'},
                          'detail': (proc.stderr or '')[-500:]}, ensure_ascii=False))
        return 2

    out = json.loads(proc.stdout.strip().splitlines()[-1])
    failed: list[str] = []
    for seed in seeds:
        r = out.get(seed, {})
        if not r.get('byteEqual'):
            failed.append(f'{seed}:byte-drift')
        if r.get('direct') != r.get('resumed'):
            failed.append(f'{seed}:resume-differs')
        if not r.get('validateOk'):
            failed.append(f'{seed}:validate-fails')
        if not r.get('catchChecksum'):
            failed.append(f'{seed}:checksum-not-caught')
        if not r.get('catchSeed'):
            failed.append(f'{seed}:seedhash-not-caught')

    ok = not failed and len(seeds) > 0
    payload = {
        'gate': 'verify_save',
        'ok': ok,
        'metrics': {
            'seeds': len(seeds),
            'midTick': args.mid,
            'endTick': args.end,
            'roundtrips': len(seeds),
            'bytes': out.get(seeds[0], {}).get('bytes', 0) if seeds else 0,
            'drift': 0 if ok else len(failed),
            'failed': len(failed),
        },
        'detail': ('R-AMP-11 现场 %d 种子存档字节级往返 + 中途续跑结局一致 + 篡改检出'
                   % len(seeds)) if ok else '失败=' + ';'.join(failed[:5]),
    }
    print(json.dumps(payload, ensure_ascii=False))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
