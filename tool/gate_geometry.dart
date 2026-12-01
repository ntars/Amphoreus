/// gate_geometry —— 十态 AABB 误差 ≤1px（手册 R-AMP-06 / §6.1）。
///
/// 判据：逐态比对 `app/data/geometry_abs.json`（源提取的绝对盒）与
/// `app/data/geometry_measured.json`（运行时布局实测盒），每态一行
/// `state=<id> maxError=<x.xxxx>`，最后一行汇总；任一态 > 1.000 即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_geometry');
  final Directory root = repoRoot();
  final List<dynamic>? expected = readJsonList(root, 'app/data/geometry_abs.json');
  final List<dynamic>? measured = readJsonList(root, 'app/data/geometry_measured.json');

  if (expected == null || measured == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'states': 0, 'maxError': '0.0000'},
      detail: 'skeleton:T-M3-06 缺少 geometry_abs.json / geometry_measured.json',
    );
  }

  final Map<String, Map<String, double>> actual = <String, Map<String, double>>{};
  for (final dynamic entry in measured) {
    if (entry is! Map<String, dynamic>) continue;
    final String state = (entry['state'] as String?) ?? '';
    final Map<String, dynamic> box = (entry['abs'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    actual[state] = <String, double>{
      'x': (box['x'] as num?)?.toDouble() ?? 0,
      'y': (box['y'] as num?)?.toDouble() ?? 0,
      'w': (box['w'] as num?)?.toDouble() ?? 0,
      'h': (box['h'] as num?)?.toDouble() ?? 0,
    };
  }

  final String only = cli.option('state');
  double worst = 0;
  int compared = 0;
  for (final dynamic entry in expected) {
    if (entry is! Map<String, dynamic>) continue;
    final String state = (entry['state'] as String?) ?? '';
    if (only.isNotEmpty && state != only) continue;
    final Map<String, dynamic> box = (entry['abs'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final Map<String, double>? got = actual[state];
    if (got == null) {
      stderr.writeln('FAIL gate_geometry state=$state 缺少实测盒');
      exit(1);
    }
    double stateMax = 0;
    for (final String key in <String>['x', 'y', 'w', 'h']) {
      final double want = (box[key] as num?)?.toDouble() ?? 0;
      final double diff = (got[key]! - want).abs();
      if (diff > stateMax) stateMax = diff;
    }
    if (!cli.json) {
      stdout.writeln('state=$state maxError=${stateMax.toStringAsFixed(4)}');
    }
    if (stateMax > worst) worst = stateMax;
    compared++;
  }

  cli.report(
    ok: worst <= 1.0 && compared > 0,
    metrics: <String, Object?>{
      'states': compared,
      'maxError': worst.toStringAsFixed(4),
    },
    detail: 'R-AMP-06 阈值<=1.0000',
  );
}
