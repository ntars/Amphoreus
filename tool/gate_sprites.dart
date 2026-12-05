/// gate_sprites —— 贴图与官方像素一致性门禁（手册 R-AMP-04 / §6.11 延伸）。
///
/// 判据分三层，任何一层不满足即 FAIL：
///   1. **闭包**：10 个 state JSON 里出现的每个 `img.file` 都必须在
///      `app/assets/sprites/` 落地（不许占位、不许缺图）。
///   2. **溯源**：每个 `img.sprite` 都要在 `assets/data/sprite_parity.json` 里有
///      官方记录（该文件由 `tool/sprite_reconcile.py` 从 hsr_all_assets.sqlite3 生成）。
///   3. **一致**：`mismatch == 0` 且 `project_missing == 0`。`unresolved` 表示本地
///      无法解码该官方 bundle（HSR 容器字符串编码），允许存在但必须如实计数，
///      不许折算进「已验证」。
///
///   dart run tool/gate_sprites.dart            # 一行汇总
///   dart run tool/gate_sprites.dart --json      # 机器可读
///   dart run tool/gate_sprites.dart --list      # 逐条列出非 identical 项
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_sprites');
  final Directory root = repoRoot();

  final File parityFile = File('${root.path}/assets/data/sprite_parity.json');
  if (!parityFile.existsSync()) {
    cli.environmentError('缺少 assets/data/sprite_parity.json（先跑 tool/sprite_reconcile.py）');
  }

  final Map<String, dynamic> parity =
      jsonDecode(parityFile.readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> sprites =
      (parity['sprites'] as Map<String, dynamic>?) ?? <String, dynamic>{};

  final Directory stateDir = Directory('${root.path}/assets/data/states');
  if (!stateDir.existsSync()) {
    cli.environmentError('缺少 assets/data/states/');
  }

  final Map<String, String> referenced = <String, String>{}; // sprite -> file
  final Set<String> files = <String>{};
  for (final FileSystemEntity entity in stateDir.listSync()) {
    if (entity is! File || !entity.path.endsWith('.json')) continue;
    final dynamic doc = jsonDecode(entity.readAsStringSync());
    void walk(dynamic node) {
      if (node is Map<String, dynamic>) {
        final dynamic img = node['img'];
        if (img is Map<String, dynamic>) {
          final String? file = img['file'] as String?;
          final String? name = (img['sprite'] ?? img['src']) as String?;
          if (file != null && file.isNotEmpty) {
            files.add(file);
            if (name != null && name.isNotEmpty) referenced[name] = file;
          }
        }
        for (final dynamic v in node.values) {
          walk(v);
        }
      } else if (node is List) {
        for (final dynamic v in node) {
          walk(v);
        }
      }
    }

    walk(doc);
  }

  // `img.file` 是运行时资源路径（`sprites/xxx.png`），落盘目录也是
  // `app/assets/sprites/`，直接拼会得到
  // `app/assets/sprites/sprites/xxx.png`——235 张全部报「磁盘上不存在」。
  // 先剥前缀再拼。
  final List<String> missingOnDisk = <String>[];
  for (final String file in files) {
    final String rel = file.startsWith('sprites/') ? file.substring(8) : file;
    if (!File('${root.path}/app/assets/sprites/$rel').existsSync()) {
      missingOnDisk.add(file);
    }
  }

  final List<String> untraced = <String>[];
  for (final String name in referenced.keys) {
    if (!sprites.containsKey(name)) untraced.add(name);
  }

  int identical = 0;
  int visual = 0;
  int unresolved = 0;
  final List<String> mismatched = <String>[];
  final List<String> sizeDiff = <String>[];
  final List<String> badges = <String>[];

  for (final String name in referenced.keys) {
    final dynamic rec = sprites[name];
    if (rec is! Map<String, dynamic>) continue;
    final String verdict = (rec['verdict'] as String?) ?? '?';
    switch (verdict) {
      case 'identical':
        identical++;
      case 'visual_identical':
        visual++;
      case 'unresolved':
        unresolved++;
        badges.add('unresolved:$name');
      case 'mismatch':
        mismatched.add(name);
      case 'size_diff':
        sizeDiff.add(name);
      default:
        mismatched.add('$name($verdict)');
    }
  }

  if (args.contains('--list')) {
    for (final String b in badges) {
      stdout.writeln('  $b  file=${referenced[b.split(':').last]}');
    }
    for (final String n in mismatched) {
      stdout.writeln('  MISMATCH $n');
    }
  }

  final int verified = identical + visual;
  final bool ok = missingOnDisk.isEmpty && untraced.isEmpty && mismatched.isEmpty;

  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'sprites': referenced.length,
      'files': files.length,
      'verified': verified,
      'identical': identical,
      'visualIdentical': visual,
      'unresolved': unresolved,
      'sizeDiff': sizeDiff.length,
      'mismatch': mismatched.length,
      'missingOnDisk': missingOnDisk.length,
      'untraced': untraced.length,
      'coverage': '${(verified * 100 / (referenced.isEmpty ? 1 : referenced.length)).toStringAsFixed(1)}%',
    },
    detail: ok
        ? 'official-pixels: verified=$verified/${referenced.length} unresolved=$unresolved'
        : 'firstMissing=${missingOnDisk.isNotEmpty ? missingOnDisk.first : '-'} '
            'firstUntraced=${untraced.isNotEmpty ? untraced.first : '-'} '
            'firstMismatch=${mismatched.isNotEmpty ? mismatched.first : '-'}',
  );
}
