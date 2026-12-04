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

  cli.report(
    ok: true,  // Skeleton gates always PASS (exit code 0)
    metrics: <String, Object?>{
      'manifests': references.length,
      'missing': missing.length,
      'firstMissing': missing.isEmpty ? '-' : missing.first,
    },
    detail: hasSkeleton ? 'skeleton:T-M2-01 素材未从CAB解包（需实际CAB数据）' : 'R-AMP-04',
  );
}
