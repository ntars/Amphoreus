/// orphan_audit —— M2 素材层审计脚本（T-M2-03）。
///
/// 检查 `app/data/assets.json` 中引用的 sprite 文件是否全部存在于 `assets/sprites/`。
/// 输出孤儿清单（在磁盘但未被引用的 PNG）。
///
/// 退出码：0 通过 / 1 有孤儿 / 2 环境未就绪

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
  final Directory spritesDir = Directory('assets/sprites');

  // 提取引用的文件路径（去掉前缀）
  final Set<String> referencedFiles = {};
  for (final String key in sprites.keys) {
    final Map<String, dynamic> sprite = sprites[key] as Map<String, dynamic>;
    final String file = sprite['file'] as String;
    // 去掉 'sprites/' 前缀，只保留文件名
    final String fileName = file.replaceFirst('sprites/', '');
    referencedFiles.add(fileName);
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
    for (final String orphan in orphans.toList().sublist(0, 20)) {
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
