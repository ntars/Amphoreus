/// simulate —— 种子 → 结局的纯函数入口（R-AMP-09 / 判据 8）。
///
/// `(seed, ticks) → 结局摘要`。同种子 + 同 tick 数必得同一摘要；
/// 倍速不参与（R-AMP-10），所以 1× 与 100× 跑同一 tick 数结局相同。
///
/// 结局摘要取世界状态的可判定数值（cycle / sparks / equation / black_tide /
/// entropy + 城邦失守数），不含事件文案——文案含格式化浮点，跨版本可能漂移，
/// 而判据 8 关心的是「历史是否确定」。
library;

import 'dart:convert';

import 'prng.dart';
import 'seed.dart';
import 'world.dart';

/// 跑 ticks 拍，返回结局摘要字符串（供哈希）。
String simulateEnding(String seed, int ticks) {
  final String? err = validateSeed(seed);
  if (err != null) throw ArgumentError(err);
  // 取 64 位哈希的低 32 位作为 world seed：tickRng 里要乘 1000003，
  // 32 位 × 1000003 < 2^53，在 Web 的 53 位 double 上不丢精度（手册 §C.4）。
  final int worldSeed = hashSeed(seed).toUnsigned(32).toInt();
  final WorldState st = WorldState.fresh(worldSeed);
  for (int i = 0; i < ticks; i++) {
    advance(st);
    if (shouldRecreate(st)) retideForCycle(st);
  }
  final int fallen = st.cities.values.where((c) => c.fallen).length;
  final Map<String, dynamic> summary = <String, dynamic>{
    'seed': seed,
    'ticks': ticks,
    'cycle': st.cycle,
    'sparks': st.sparksTaken,
    'equation': (st.equation * 1e6).round(),
    'blackTide': (st.blackTide * 1e6).round(),
    'entropy': (st.entropy * 1e6).round(),
    'fallen': fallen,
  };
  return jsonEncode(summary);
}

/// 倍速无关性：同一 tick 数下，不同倍速的结局摘要必须相同。
/// 倍速只影响「多久跑完 tick」，不参与 PRNG，因此本函数根本不接受倍速参数。
String simulateEndingAtSpeed(String seed, int ticks, int speed) =>
    simulateEnding(seed, ticks);
