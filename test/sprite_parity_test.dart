import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// R-AMP-04 延伸验收：`assets/data/sprite_parity.json` 是贴图与官方像素一致性的
/// 台账，由 `tool/sprite_reconcile.py` 从 `hsr_all_assets.sqlite3` + `hsr-export-full`
/// 生成。本测试把这份台账钉死，避免有人改动贴图或状态文件后不自知地弄坏一致性。
///
/// 关键数字（工具实测，非估计）：
///   identical 146 + visual_identical 34 = 180 张已验证
///   mismatch 0   可见差异必须永远是 0
///   unresolved 53  本地无法解码 official bundle（type tree 缺失），允许存在但必须计数
void main() {
  late Map<String, dynamic> parity;
  late Map<String, dynamic> sprites;

  setUpAll(() {
    final File file = File('assets/data/sprite_parity.json');
    expect(file.existsSync(), isTrue,
        reason: 'assets/data/sprite_parity.json 不存在，先跑 tool/sprite_reconcile.py');
    parity = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    sprites = (parity['sprites'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  });

  test('schema 与生成来源', () {
    expect(parity['schema'], 'amphoreus/sprite-parity@1');
    expect(parity['generatedFrom'], contains('UnityPy'));
    expect(parity['tolerance'], 2.0);
  });

  test('计数与逐条 verdict 完全对账', () {
    final Map<String, int> counted = <String, int>{};
    for (final Map<String, dynamic> rec in sprites.values.cast<Map<String, dynamic>>()) {
      final String verdict = (rec['verdict'] as String?) ?? '?';
      counted[verdict] = (counted[verdict] ?? 0) + 1;
    }

    final Map<String, dynamic> reported =
        (parity['counts'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    expect(parity['total'], sprites.length);
    for (final String key in <String>[
      'identical',
      'visual_identical',
      'size_diff',
      'mismatch',
      'unresolved',
      'project_missing',
    ]) {
      expect(counted[key] ?? 0, reported[key],
          reason: 'counts.$key 与逐条统计不一致');
    }
  });

  test('零可见差异：mismatch 必须为 0', () {
    final int mismatch = (parity['counts'] as Map<String, dynamic>)['mismatch'] as int? ?? -1;
    expect(mismatch, 0, reason: '有贴图与官方像素存在可见差异，见 gate_sprites --list');
  });

  test('已验证贴图不少于 180 张', () {
    final int identical = (parity['counts'] as Map<String, dynamic>)['identical'] as int? ?? 0;
    final int visual =
        (parity['counts'] as Map<String, dynamic>)['visual_identical'] as int? ?? 0;
    expect(identical + visual, greaterThanOrEqualTo(180));
  });

  test('每张被引用的贴图都能在磁盘找到实体文件', () {
    final List<String> missing = <String>[];
    for (final Map<String, dynamic> rec in sprites.values.cast<Map<String, dynamic>>()) {
      final String file = (rec['file'] as String?) ?? '';
      if (file.isEmpty) continue;
      if (!File('app/assets/sprites/$file').existsSync()) missing.add(file);
    }
    expect(missing, isEmpty, reason: '缺文件: ${missing.take(5).join(", ")}');
  });

  test('visual_identical 的 delta 不超过容差', () {
    final double tolerance = (parity['tolerance'] as num?)?.toDouble() ?? 2.0;
    for (final Map<String, dynamic> rec in sprites.values.cast<Map<String, dynamic>>()) {
      if (rec['verdict'] != 'visual_identical') continue;
      final double delta = (rec['delta'] as num?)?.toDouble() ?? 999;
      expect(delta, lessThanOrEqualTo(tolerance),
          reason: '${rec['file']} delta=$delta 超出容差');
    }
  });
}
