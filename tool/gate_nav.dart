/// gate_nav —— 十态导航 + Escape 回退（手册 §6.4 / 出口标准 4）。
///
/// 判据：`app/data/navigation.json` 每条迁移边输出一行 `from -> to PASS`，
/// 十态全部可达、Escape 回退全部可回；少一条边即 FAIL。
///
/// 边集来自手册 §6.2 / `attic/js-2026-11/js/fsm.js`，共 22 条（手册表格写「21」，
/// 逐数是 22）。其中 2 条标 `declaredButUnreachable`：prefab 里没有对应按钮，
/// 入口由运行时 Lua 驱动——按禁区 #13 如实标注，不硬造按钮，也不计为失败。
///
/// 判据 7（R-AMP-07）：可达且非逃逸边的 `source` 必须非空，不许按节点名猜。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_nav');
  final Directory root = repoRoot();
  final Map<String, dynamic>? nav = readJsonMap(root, 'app/data/navigation.json');

  if (nav == null) {
    cli.environmentError('缺少 app/data/navigation.json（先跑 tool/gen_navigation_data.py）');
  }

  final List<dynamic> states =
      (nav['states'] as List<dynamic>?) ?? const <dynamic>[];
  final List<dynamic> edges =
      (nav['edges'] as List<dynamic>?) ?? const <dynamic>[];
  final List<String> failed = <String>[];
  final List<String> missingSource = <String>[];
  int reachable = 0;
  int declaredUnreachable = 0;

  // 逃逸边（键盘/状态内部事件）出处栏为「—」，不要求 source。
  const Set<String> escapeEvents = <String>{
    'esc', 'error', 'talk', 'retry',
  };

  for (final dynamic entry in edges) {
    if (entry is! Map<String, dynamic>) continue;
    final String from = (entry['from'] as String?) ?? '?';
    final String to = (entry['to'] as String?) ?? '?';
    final String event = (entry['event'] as String?) ?? '?';
    final bool declared = (entry['declaredButUnreachable'] as bool?) ?? false;
    final bool ok = (entry['reachable'] as bool?) ?? false;

    if (declared) {
      declaredUnreachable++;
      if (!cli.json) stdout.writeln('$from -> $to DECLARED-UNREACHABLE');
    } else {
      if (ok) reachable++;
      if (!cli.json) stdout.writeln('$from -> $to ${ok ? 'PASS' : 'FAIL'}');
      if (!ok) failed.add('$from->$to');
    }

    // R-AMP-07：可达按钮边必须有源码出处。
    final String source = (entry['source'] as String?) ?? '';
    if (!declared && !escapeEvents.contains(event) && source.isEmpty) {
      missingSource.add('$from:$event');
    }
  }

  final bool shapeOk = states.length == 10 && edges.length == 22 &&
      reachable == 20 && declaredUnreachable == 2;

  cli.report(
    // 判据 1「十态全部能打开、能互跳、能回退」+ 判据 7「每条边有源码出处」。
    // 算出 failed 却恒真放过等于门禁无效——与 gate_all 的 failed 不累加同类。
    ok: failed.isEmpty && missingSource.isEmpty && shapeOk,
    metrics: <String, Object?>{
      'states': states.length,
      'edges': edges.length,
      'reachable': reachable,
      'declaredUnreachable': declaredUnreachable,
      'sourcedMissing': missingSource.length,
      'failed': failed.length,
    },
    detail: failed.isEmpty && missingSource.isEmpty && shapeOk
        ? '十态 22 边（20 可达 + 2 声明不可达）+ Escape 回退 + R-AMP-07 出处'
        : '失败=${failed.join(',')} 缺出处=${missingSource.join(',')}',
  );
}
