/// gate_bundle —— 资源束装配门禁（R-AMP-04 的运行时可加载性）。
///
/// 三个断言，任一不满足即 FAIL：
///   1. **声明**：`pubspec.yaml` 的 `assets:` 必须声明运行时真正要读的路径
///      （`sprites/`、`fonts/`、`app/data/anim/clips/`、`bindings.json`、`spine.json`）。
///      少一条，PWA 里就 `rootBundle` 取不到，动画/贴图整块失效。
///   2. **镜像**：`sprites/`、`fonts/` 必须与权威目录 `app/assets/sprites/`、
///      `assets/fonts/` 逐字节一致（历史事故：镜像里是 241 张 70 字节占位符和
///      0 字节字体，门禁全绿而运行时画色块）。
///   3. **非空**：`fonts/RPG_CN.ttf` 必须 > 1MB。
///
///   dart run tool/gate_bundle.dart            # 一行汇总
///   dart run tool/gate_bundle.dart --json      # 机器可读
///
/// 修法：`dart run tool/sync_runtime_assets.dart`。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';

import 'lib/gate_io.dart';
import 'lib/sha256.dart';

/// 运行时镜像 → 权威来源（与 tool/sync_runtime_assets.dart 保持一致，取并集）。
const Map<String, List<String>> _mirrors = <String, List<String>>{
  'sprites': <String>['app/assets/sprites'],
  'fonts': <String>['assets/fonts', 'app/assets/fonts'],
};

/// pubspec.yaml `assets:` 里必须出现的条目。
const List<String> _requiredDeclarations = <String>[
  'sprites/',
  'fonts/',
  'app/data/anim/clips/',
  'app/data/anim/bindings.json',
  'app/data/spine.json',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_bundle');
  final Directory root = repoRoot();

  final File pubspec = File('${root.path}/pubspec.yaml');
  if (!pubspec.existsSync()) cli.environmentError('缺少 pubspec.yaml');
  final String manifest = pubspec.readAsStringSync();

  // 只扫描 `assets:` 段落，避免把注释里的示例当成声明。
  final int assetsAt = manifest.indexOf(RegExp(r'^\s{2}assets:', multiLine: true));
  String section = '';
  if (assetsAt >= 0) {
    final int end = manifest.indexOf(RegExp(r'^\s{2}\S', multiLine: true), assetsAt + 1);
    section = manifest.substring(assetsAt, end < 0 ? manifest.length : end);
  }

  final List<String> missingDeclaration = <String>[];
  for (final String entry in _requiredDeclarations) {
    // pubspec 条目形如 `    - sprites/`，注释用 `#` 分隔，所以按行首匹配。
    final bool declared = RegExp(
      '^\\s*-\\s*${RegExp.escape(entry)}(\\s|#|\$)',
      multiLine: true,
    ).hasMatch(section);
    if (!declared) missingDeclaration.add(entry);
  }

  int compared = 0;
  final List<String> drifted = <String>[];
  final List<String> missingSource = <String>[];
  for (final MapEntry<String, List<String>> pair in _mirrors.entries) {
    final Directory dst = Directory('${root.path}/${pair.key}');
    if (!dst.existsSync()) {
      drifted.add('${pair.key}/ (整目录缺失)');
      continue;
    }
    final Map<String, File> source = <String, File>{};
    for (final String from in pair.value) {
      final Directory src = Directory('${root.path}/$from');
      if (!src.existsSync()) {
        missingSource.add(from);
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
    for (final MapEntry<String, File> e in source.entries) {
      compared++;
      final File? have = mirror[e.key];
      final bool same = have != null &&
          have.lengthSync() == e.value.lengthSync() &&
          sha256Hex(have.readAsBytesSync()) == sha256Hex(e.value.readAsBytesSync());
      if (!same) drifted.add('${pair.key}/${e.key}');
    }
    for (final String extra in mirror.keys) {
      if (!source.containsKey(extra)) drifted.add('${pair.key}/$extra (多余)');
    }
  }

  final File font = File('${root.path}/fonts/RPG_CN.ttf');
  final int fontBytes = font.existsSync() ? font.lengthSync() : 0;

  final bool ok = missingDeclaration.isEmpty &&
      drifted.isEmpty &&
      missingSource.isEmpty &&
      fontBytes > 1000000;

  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'declared': _requiredDeclarations.length - missingDeclaration.length,
      'declareMissing': missingDeclaration.length,
      'mirrored': compared,
      'drift': drifted.length,
      'fontBytes': fontBytes,
    },
    detail: ok
        ? 'runtime-bundle: ${_requiredDeclarations.length} 条目已声明，镜像 $compared 个文件一致'
        : 'firstDeclareMissing=${missingDeclaration.isNotEmpty ? missingDeclaration.first : '-'} '
            'firstDrift=${drifted.isNotEmpty ? drifted.first : '-'} '
            'firstMissingSource=${missingSource.isNotEmpty ? missingSource.first : '-'}',
  );
}
