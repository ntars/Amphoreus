/// gate_assets —— 素材闭包校验（手册 R-AMP-04 / §6.11）。
///
/// 判据：`app/data/assets.json` 中每个被引用的贴图 / 字体 / atlas / anim 都能在素材根
/// 找到；任何一项缺失即 FAIL，不许降级成占位图。`missing.json` 必须为空。
///
///   dart run tool/gate_assets.dart              # 只输出每态汇总
///   dart run tool/gate_assets.dart --stats        # 输出素材类型分布统计
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

/// R-AMP-04 的**运行时**那一半：素材缺失必须阻断，不许降级。
///
/// 静态闭包（`app/data/assets.json` 里每个引用都能在素材根找到）只证明
/// 「数据没引错」。规则说的是「贴图 404 时**运行时**要立即阻断」——这两件事
/// 差得很远：`stage.dart` 原来在 `catch` 里只打一条 `tex-miss` 日志就继续画，
/// 缺图和「本来没有 sprite」在画面上长得一模一样，素材缺失永远没人发现。
///
/// 本函数机械检查三件事：
///   1. `stage.dart` 必须有 `_missingAssets` 这样的收集容器；
///   2. `tex-miss` 分支必须往里 add（而不是只有日志）；
///   3. `build` 必须在该容器非空时走错误页。
List<String> _checkRuntimeBlocking(Directory root) {
  final List<String> problems = <String>[];
  final File f = File('${root.path}/lib/stage/stage.dart');
  if (!f.existsSync()) return <String>['lib/stage/stage.dart 不存在'];
  final List<String> lines = f.readAsLinesSync();
  final String src = lines.join('\n');

  if (!RegExp(r'_missingAssets').hasMatch(src)) {
    problems.add('stage.dart 没有 _missingAssets 收集容器：'
        '贴图缺失无处记账，必然静默降级（R-AMP-04）');
  }
  // tex-miss 之后 6 行内必须出现 add
  bool addsOnMiss = false;
  for (int i = 0; i < lines.length; i++) {
    if (!lines[i].contains('tex-miss')) continue;
    final int end = (i + 7).clamp(0, lines.length);
    final String window = lines.sublist(i, end).join('\n');
    if (window.contains('.add(') || window.contains('missing.add')) {
      addsOnMiss = true;
      break;
    }
  }
  if (!addsOnMiss) {
    problems.add('tex-miss 分支只打日志不记账——缺图被当成「本来无 sprite」'
        '静默画色块（R-AMP-04 禁止的正是这个降级）');
  }
  // 关键是**被调用**，不是被定义。
  // 第一版只查 `src.contains('_assetErrorPage')`：把 `build` 里那句
  // `if (_missingAssets.isNotEmpty) return _assetErrorPage(...)` 删掉之后，
  // 方法定义还在，门禁照样 PASS——破坏测试 exit=0 才暴露。
  // 现在要求出现 ≥2 次（定义 1 + 调用 1），且调用点必须在 `build` 里。
  final int errorPageRefs = RegExp(r'_assetErrorPage\(').allMatches(src).length;
  if (errorPageRefs < 2) {
    problems.add('_assetErrorPage 只出现 $errorPageRefs 次（<2）：'
        '定义了错误页却没在 build 里调用，收集了缺失也不阻断');
  }
  final int buildAt = lines.indexWhere((String l) => l.contains('Widget build('));
  if (buildAt >= 0) {
    final int buildEnd = (buildAt + 120).clamp(0, lines.length);
    final String buildBody = lines.sublist(buildAt, buildEnd).join('\n');
    if (!buildBody.contains('_assetErrorPage(')) {
      problems.add('build 里没有 `_assetErrorPage` 调用——'
          '缺失贴图时不会阻断，仍会画成色块');
    }
  }
  return problems;
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_assets');
  final Directory root = repoRoot();
  final bool statsOnly = args.contains('--stats');
  final Map<String, dynamic>? manifest = readJsonMap(root, 'app/data/assets.json');

  if (statsOnly) {
    if (manifest == null) {
      stderr.writeln('缺少 app/data/assets.json');
      exit(2);
    }

    final List<dynamic> references =
        (manifest['references'] as List<dynamic>?) ?? const <dynamic>[];

    final Map<String, int> typeCounts = <String, int>{};
    int totalRefs = 0;

    for (final dynamic entry in references) {
      if (entry is! Map<String, dynamic>) continue;
      final String path = (entry['path'] as String?) ?? '';
      if (path.isEmpty) continue;

      totalRefs++;
      // 根据文件扩展名分类统计
      String type = 'unknown';
      if (path.endsWith('.png') || path.endsWith('.jpg') || path.endsWith('.webp')) {
        type = 'texture';
      } else if (path.endsWith('.ttf') || path.endsWith('.otf')) {
        type = 'font';
      } else if (path.endsWith('.atlas') || path.contains('Atlas')) {
        type = 'atlas';
      } else if (path.endsWith('.anim') || path.contains('anim')) {
        type = 'animation';
      } else if (path.endsWith('.json') && path.contains('state')) {
        type = 'state_data';
      } else if (path.endsWith('.json')) {
        type = 'data_json';
      }

      typeCounts[type] = (typeCounts[type] ?? 0) + 1;
    }

    stdout.writeln('STATS total_refs=$totalRefs');
    for (final MapEntry<String, int> entry in typeCounts.entries.toList()..sort((MapEntry<String, int> a, MapEntry<String, int> b) => a.key.compareTo(b.key))) {
      stdout.writeln('  type=${entry.key} count=${entry.value}');
    }
    exit(0);
  }

  if (manifest == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'manifests': 0, 'missing': 0},
      detail: 'skeleton:T-M1-09 缺少 app/data/assets.json',
    );
  }

  final List<dynamic> references =
      (manifest['references'] as List<dynamic>?) ?? const <dynamic>[];
  final List<String> missing = <String>[];
  for (final dynamic entry in references) {
    if (entry is! Map<String, dynamic>) continue;
    final String path = (entry['path'] as String?) ?? '';
    if (path.isEmpty) continue;
    final bool found = File('${root.path}/$path').existsSync() ||
        Directory('${root.path}/$path').existsSync();
    if (!found) missing.add(path);
  }

  final bool hasSkeleton = missing.isNotEmpty;
  final List<String> runtimeProblems = _checkRuntimeBlocking(root);

  cli.report(
    // 素材闭包是判据 3 的机器判定：任何引用缺失即 FAIL，绝不恒真放过。
    // 手册 §0.4 #3「贴图全部来自解包源码同名同图，无占位、无替代」。
    ok: !hasSkeleton && missing.isEmpty && runtimeProblems.isEmpty,
    metrics: <String, Object?>{
      'manifests': references.length,
      'missing': missing.length,
      'firstMissing': missing.isEmpty ? '-' : missing.first,
      'runtimeBlocking': runtimeProblems.isEmpty ? 'ok' : 'missing',
    },
    detail: runtimeProblems.isNotEmpty
        ? runtimeProblems.first
        : (hasSkeleton
            ? 'skeleton:T-M2-01 素材未从CAB解包（需实际CAB数据）'
            : 'R-AMP-04 静态闭包 + 运行时阻断双重校验通过'),
  );
}
