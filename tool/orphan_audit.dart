// orphan_audit —— M2 素材层审计脚本（T-M2-03）。

import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final File manifestFile = File('app/data/assets.json');
  if (!manifestFile.existsSync()) {
    stderr.writeln('FAIL orphan_audit app/data/assets.json 不存在');
    exit(2);
  }

  final Map<String, dynamic> manifest =
      (JsonDecoder().convert(manifestFile.readAsStringSync()) as Map).cast<String, dynamic>();

  final Map<String, dynamic> sprites = manifest['sprites'] as Map<String, dynamic>;
  // 运行时素材目录是 `app/assets/sprites/`（pubspec 的 `sprites/` 由
  // `tool/sync_runtime_assets.dart` 从这里镜像出去）。
  //
  // 此前扫的是 `assets/sprites/` —— 那是个遗留目录（276 个文件，含早期手工
  // 裁图如 `official_home_2560.png`、`click_path.png`），**不被运行时使用**，
  // 于是「18 孤儿」被算成 35 孤儿，且把一堆早已废弃的开发期图片当成审计对象。
  final Directory spritesDir = Directory('app/assets/sprites');

  // 「被使用」有两种口径，必须分开算：
  //
  //  · manifestFiles —— `app/data/assets.json` 登记过的（241 项）
  //  · renderedFiles —— 十态状态 JSON 里真的有节点引用的（235 项）
  //
  // 手册 §16.3 说的「18 孤儿」用的是**渲染口径**：登记了但没有任何节点引用，
  // 等于素材躺在仓库里却不上屏，同样该清理。只按 manifest 算会漏掉 6 个。
  final Set<String> manifestFiles = <String>{};
  for (final String key in sprites.keys) {
    final Map<String, dynamic> sprite = sprites[key] as Map<String, dynamic>;
    final String file = sprite['file'] as String;
    manifestFiles.add(file.replaceFirst('sprites/', ''));
  }

  final Set<String> referencedFiles = <String>{};
  final Directory statesDir = Directory('app/data/states');
  if (statesDir.existsSync()) {
    for (final FileSystemEntity e in statesDir.listSync()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      if (e.path.endsWith('_trace.json')) continue;
      final Object? raw = JsonDecoder().convert(e.readAsStringSync());
      if (raw is! Map) continue;
      final List<dynamic> nodes = (raw['nodes'] as List<dynamic>?) ?? const <dynamic>[];
      for (final dynamic n in nodes) {
        if (n is! Map) continue;
        final Object? img = n['img'];
        if (img is! Map) continue;
        final Object? f = img['file'];
        if (f is String && f.isNotEmpty) {
          referencedFiles.add(f.replaceFirst('sprites/', ''));
        }
      }
    }
  }

  // 扫描磁盘上的 PNG 文件
  final Set<String> diskFiles = {};
  if (spritesDir.existsSync()) {
    for (final FileSystemEntity entity in spritesDir.listSync()) {
      if (entity is File && entity.path.endsWith('.png')) {
        diskFiles.add(entity.uri.pathSegments.last);
      }
    }
  }

  // 计算孤儿（在磁盘但未被引用）
  final Set<String> orphans = diskFiles.difference(referencedFiles);

  stdout.writeln('ORPHAN_AUDIT referenced=${referencedFiles.length} disk=${diskFiles.length} orphans=${orphans.length}');

  if (orphans.isNotEmpty) {
    // 此前写死 `sublist(0, 20)`：孤儿少于 20 个时直接 RangeError 崩掉，
    // 所以这个脚本在「孤儿变少」的情况下从来没正常跑完过。
    final List<String> shown = orphans.toList()..sort();
    for (final String orphan in shown.take(20)) {
      stdout.writeln('  ORPHAN: $orphan');
    }
    if (orphans.length > 20) {
      stdout.writeln('  ... (${orphans.length - 20} more)');
    }
    stdout.writeln('FAIL orphan_audit orphans=${orphans.length}');
    exit(1);
  }

  stdout.writeln('PASS orphan_audit orphans=0');
  exit(0);
}
