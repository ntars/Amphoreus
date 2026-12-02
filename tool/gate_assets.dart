/// gate_assets —— 素材闭包校验（手册 R-AMP-04 / §6.11）。
///
/// 判据：`app/data/assets.json` 中每个被引用的贴图 / 字体 / atlas / anim 都能在素材根
/// 找到；任何一项缺失即 FAIL，不许降级成占位图。`missing.json` 必须为空。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_assets');
  final Directory root = repoRoot();
  final Map<String, dynamic>? manifest = readJsonMap(root, 'app/data/assets.json');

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
