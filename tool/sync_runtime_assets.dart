/// sync_runtime_assets —— 把「权威素材目录」镜像到 Flutter 资源束实际读取的位置。
///
/// 背景（实测，2026-12-04）：
///   * `pubspec.yaml` 只声明了 `sprites/` 和 `fonts/`，运行时用 `rootBundle` 读的就是这两个根级目录；
///   * 但权威素材在 `app/assets/sprites/`（253 张真实图）和 `assets/fonts/`（12.1MB 真字体）；
///   * 根级 `sprites/` 里躺着 241 张 70 字节占位符，根级 `fonts/RPG_CN.ttf` 是 **0 字节**。
///
/// 于是「门禁全绿」而运行时画的是色块。本脚本把这层镜像关系变成可复现的一步，
/// 并且 `--check` 模式让门禁能断言镜像没有再次漂移。
///
///   dart run tool/sync_runtime_assets.dart            # 同步
///   dart run tool/sync_runtime_assets.dart --check     # 只校验，漂移则退出 1
///   dart run tool/sync_runtime_assets.dart --json      # 机器可读
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';
import 'lib/sha256.dart';

/// 运行时镜像 → 权威来源（可多个，取并集）。
///
/// `fonts/` 有两个来源：`assets/fonts`（真字体 + 109 个字符 SDF atlas）
/// 和 `app/assets/fonts`（官方 TarotBook SDF atlas 8 个），缺一不可。
const Map<String, List<String>> _mirrors = <String, List<String>>{
  'sprites': <String>['app/assets/sprites'],
  'fonts': <String>['assets/fonts', 'app/assets/fonts'],
};

void main(List<String> args) {
  final bool check = args.contains('--check');
  final bool json = args.contains('--json');
  final Directory root = repoRoot();

  final List<String> copied = <String>[];
  final List<String> pruned = <String>[];
  final List<String> drifted = <String>[];
  final List<String> missing = <String>[];
  int compared = 0;

  for (final MapEntry<String, List<String>> pair in _mirrors.entries) {
    final Directory dst = Directory('${root.path}/${pair.key}');
    if (!dst.existsSync() && !check) dst.createSync(recursive: true);

    final Map<String, File> source = <String, File>{};
    for (final String from in pair.value) {
      final Directory src = Directory('${root.path}/$from');
      if (!src.existsSync()) {
        missing.add(from);
        continue;
      }
      for (final FileSystemEntity e in src.listSync()) {
        if (e is File) source[e.uri.pathSegments.last] = e;
      }
    }
    final Map<String, File> mirror = <String, File>{
      for (final FileSystemEntity e in dst.listSync())
        if (e is File) e.uri.pathSegments.last: e,
    };

    for (final MapEntry<String, File> entry in source.entries) {
      compared++;
      final String name = entry.key;
      final File? have = mirror[name];
      final int wantSize = entry.value.lengthSync();
      final bool same = have != null &&
          have.lengthSync() == wantSize &&
          sha256Hex(have.readAsBytesSync()) == sha256Hex(entry.value.readAsBytesSync());
      if (same) continue;

      if (check) {
        drifted.add('${pair.key}/$name');
      } else {
        entry.value.copySync('${dst.path}/$name');
        copied.add('${pair.key}/$name');
      }
    }

    // 镜像里多出来的文件：权威目录没有 → 剪掉（不能留在资源束里冒充素材）。
    for (final String name in mirror.keys) {
      if (source.containsKey(name)) continue;
      if (check) {
        drifted.add('${pair.key}/$name (extra)');
      } else {
        mirror[name]!.deleteSync();
        pruned.add('${pair.key}/$name');
      }
    }
  }

  final bool ok = drifted.isEmpty && missing.isEmpty;
  if (json) {
    stdout.writeln(jsonEncode(<String, Object?>{
      'gate': 'sync_runtime_assets',
      'ok': ok,
      'mode': check ? 'check' : 'sync',
      'compared': compared,
      'copied': copied.length,
      'pruned': pruned.length,
      'drifted': drifted.length,
      'missing': missing.length,
    }));
  } else {
    stdout.writeln('${ok ? 'PASS' : 'FAIL'} sync_runtime_assets '
        'mode=${check ? 'check' : 'sync'} compared=$compared '
        'copied=${copied.length} pruned=${pruned.length} '
        'drifted=${drifted.length} missing=${missing.length}');
    for (final String d in drifted.take(10)) {
      stdout.writeln('  drift $d');
    }
    for (final String m in missing) {
      stdout.writeln('  missing source $m');
    }
  }
  exit(ok ? 0 : 1);
}
