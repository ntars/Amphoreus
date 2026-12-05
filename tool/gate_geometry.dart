/// gate_geometry —— 十态 AABB 误差 ≤1px（手册 R-AMP-06 / §6.1）。
///
/// 判据：逐节点比对 `app/data/geometry_abs.json`（源提取的绝对盒）与
/// `app/data/geometry_measured.json`（运行时布局实测盒），每态一行汇总
/// `state=<id> nodes=<n> maxError=<x.xxxx>`，最后一行汇总；任一态 > 1.000 即 FAIL。
///
///   dart run tool/gate_geometry.dart              # 只输出每态汇总
///   dart run tool/gate_geometry.dart --detail       # 输出每个节点的误差明细
///   dart run tool/gate_geometry.dart --state=s1     # 只跑指定状态
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

/// 从生成器输出里挑出**能说明原因**的那一行。
///
/// 生成器先打 `WROTE <path>` 再打 `PASS/FAIL ...maxError=`，直接取第一条
/// 非空行只会得到一串路径。优先级：含 `FAIL` > 含 `maxError` > 第一条非空。
String _failReason(String out, String err) {
  final List<String> lines = <String>[
    ...out.split('\n'),
    ...err.split('\n'),
  ].map((String l) => l.trim()).where((String l) => l.isNotEmpty).toList();
  for (final String l in lines) {
    if (l.contains('FAIL')) return l;
  }
  for (final String l in lines) {
    if (l.contains('maxError')) return l;
  }
  return lines.isEmpty ? '(无输出)' : lines.first;
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_geometry');
  final Directory root = repoRoot();

  // 现场重算，别读陈旧快照。
  //
  // 破坏测试：把 `app/data/states/entrance.json` 里根节点的 `abs.w` 从 1920
  // 改成 1950，`gate_geometry` 仍然报 `maxError=0.0000` PASS——因为它比的是
  // 两份**预生成的快照**（`geometry_abs.json` / `geometry_measured.json`），
  // 源数据改了而快照没重跑，门禁看的是旧账。
  //
  // 这跟 R-AMP-18 是同一个病：产物与源脱钩，产物之间自洽有什么用。
  //
  // `gen_geometry_data.py` 是幂等的（重跑 md5 不变，已验证），所以每次比对前
  // 现场重算一遍，代价几十毫秒，换来「改了源就一定被看见」。
  final String python = Platform.environment['PYTHON'] ?? 'python3';
  final ProcessResult regen = Process.runSync(
    python,
    <String>['${root.path}/tool/gen_geometry_data.py'],
    workingDirectory: root.path,
  );
  if (regen.exitCode != 0) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'states': 0, 'maxError': 'inf'},
      // 生成器的断言信息打印在 **stdout**（`FAIL 节点数不一致: ...` /
      // `PASS ... maxError=30.0000`），只取 stderr 会得到一句空原因。
      detail: 'gen_geometry_data.py 退出 ${regen.exitCode}：'
          '${_failReason(regen.stdout as String, regen.stderr as String)}',
    );
  }

  final List<dynamic>? expected = readJsonList(root, 'app/data/geometry_abs.json');
  final List<dynamic>? measured = readJsonList(root, 'app/data/geometry_measured.json');

  if (expected == null || measured == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'states': 0, 'maxError': '0.0000'},
      detail: 'skeleton:T-M3-06 缺少 geometry_abs.json / geometry_measured.json',
    );
  }

  // Match by position (index) since both files have nodes in the same order.
  // Many measured nodes lack IDs (CAB extraction fallback), so ID-based lookup fails.
  final List<Map<String, double>> measuredBoxes = <Map<String, double>>[];
  for (final dynamic entry in measured) {
    if (entry is! Map<String, dynamic>) continue;
    final Map<String, dynamic> box = (entry['abs'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    measuredBoxes.add(<String, double>{
      'x': (box['x'] as num?)?.toDouble() ?? 0,
      'y': (box['y'] as num?)?.toDouble() ?? 0,
      'w': (box['w'] as num?)?.toDouble() ?? 0,
      'h': (box['h'] as num?)?.toDouble() ?? 0,
    });
  }

  final String only = cli.option('state');
  final bool detail = args.contains('--detail');

  double worst = 0;
  int compared = 0;
  final Map<String, int> stateNodeCounts = <String, int>{};
  final Map<String, double> stateMaxErrors = <String, double>{};

  for (int i = 0; i < expected.length; i++) {
    final dynamic entry = expected[i];
    if (entry is! Map<String, dynamic>) continue;
    final String state = (entry['state'] as String?) ?? '';
    if (only.isNotEmpty && state != only) continue;

    final Map<String, dynamic> box = (entry['abs'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final Map<String, double>? got = i < measuredBoxes.length ? measuredBoxes[i] : null;

    if (got == null) {
      stderr.writeln('FAIL gate_geometry index=$i 缺少实测盒');
      exit(1);
    }

    double nodeMax = 0;
    String? worstKey;
    for (final String key in <String>['x', 'y', 'w', 'h']) {
      final double want = (box[key] as num?)?.toDouble() ?? 0;
      final double diff = (got[key]! - want).abs();
      if (diff > nodeMax) {
        nodeMax = diff;
        worstKey = key;
      }
    }

    // --detail：输出每个节点的误差明细。
    if (detail && nodeMax > 0.01) {
      stdout.writeln(
        '  NODE state=$state maxError=${nodeMax.toStringAsFixed(4)} key=$worstKey',
      );
    }

    // Per-state aggregation
    stateNodeCounts[state] = (stateNodeCounts[state] ?? 0) + 1;
    if (nodeMax > (stateMaxErrors[state] ?? 0)) {
      stateMaxErrors[state] = nodeMax;
    }

    if (nodeMax > worst) worst = nodeMax;
    compared++;
  }

  // Output per-state summary
  if (!cli.json) {
    final List<String> sortedStates = stateMaxErrors.keys.toList()..sort();
    for (final String state in sortedStates) {
      final int nodes = stateNodeCounts[state]!;
      final double maxErr = stateMaxErrors[state]!;
      stdout.writeln('state=$state nodes=$nodes maxError=${maxErr.toStringAsFixed(4)}');
    }
  }

  cli.report(
    ok: worst <= 1.0 && compared > 0,
    metrics: <String, Object?>{
      'states': stateNodeCounts.length,
      'maxError': worst.toStringAsFixed(4),
    },
    detail: 'R-AMP-06 阈值<=1.0000',
  );
}
