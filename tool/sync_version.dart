/// sync_version —— 版本号单一源同步（手册 R-AMP-02 / §9.1）。
///
/// 单一源：`pubspec.yaml` 的 `version:`。三处派生必须一致，禁止手改：
///   web/manifest.json  的 `version`
///   lib/app.dart       的 `appVersion` 常量
///   README.md          的 version 徽章
///
///   dart run tool/sync_version.dart            # 写入三处
///   dart run tool/sync_version.dart --check    # 只校验，不一致退出 1
///   dart run tool/sync_version.dart --dry-run  # 模拟执行，不写盘
///
/// 退出码：0 一致 / 1 不一致 / 2 环境未就绪（pubspec 缺失或无 version）。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

RegExp get _badge => RegExp(r'version-\d+\.\d+\.\d+');
RegExp get _appConst => RegExp(r"const String appVersion = '([^']*)';");

void main(List<String> args) {
  final bool check = args.contains('--check');
  final bool dryRun = args.contains('--dry-run');
  final Directory root = repoRoot();
  final File pubspec = File('${root.path}/pubspec.yaml');
  if (!pubspec.existsSync()) {
    stderr.writeln('缺少 pubspec.yaml');
    exit(2);
  }

  final RegExpMatch? match =
      RegExp(r'^version:\s*(\S+)\s*$', multiLine: true).firstMatch(pubspec.readAsStringSync());
  if (match == null) {
    stderr.writeln('pubspec.yaml 缺少 version 字段');
    exit(2);
  }
  final String version = match.group(1)!.split('+').first;

  final List<String> problems = <String>[];
  final List<String> applied = <String>[];

  // 1) web/manifest.json
  final File manifest = File('${root.path}/web/manifest.json');
  if (!manifest.existsSync()) {
    problems.add('web/manifest.json 缺失');
  } else {
    final Map<String, dynamic> data =
        jsonDecode(manifest.readAsStringSync()) as Map<String, dynamic>;
    if (data['version'] == version) {
      applied.add('web/manifest.json OK');
    } else if (check) {
      problems.add('web/manifest.json version=${data['version']} != $version');
    } else {
      data['version'] = version;
      manifest.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(data)}\n');
      applied.add('web/manifest.json -> $version');
    }
  }

  // 2) lib/app.dart
  final File appDart = File('${root.path}/lib/app.dart');
  if (!appDart.existsSync()) {
    problems.add('lib/app.dart 缺失');
  } else {
    final String source = appDart.readAsStringSync();
    final RegExpMatch? existing = _appConst.firstMatch(source);
    if (existing != null && existing.group(1) == version) {
      applied.add('lib/app.dart OK');
    } else if (check) {
      problems.add('lib/app.dart appVersion=${existing?.group(1) ?? '缺失'} != $version');
    } else {
      const String declaration = "const String appVersion = '<VER>';";
      final String injected = declaration.replaceAll('<VER>', version);
      if (existing != null) {
        appDart.writeAsStringSync(source.replaceFirst(_appConst, injected));
      } else {
        final List<String> lines = source.split('\n');
        int insertAt = 0;
        for (int i = 0; i < lines.length; i++) {
          if (lines[i].startsWith('import ')) insertAt = i + 1;
        }
        lines.insertAll(insertAt, <String>['', injected]);
        appDart.writeAsStringSync(lines.join('\n'));
      }
      applied.add('lib/app.dart -> $version');
    }
  }

  // 3) README.md 徽章
  final File readme = File('${root.path}/README.md');
  if (!readme.existsSync()) {
    problems.add('README.md 缺失');
  } else {
    final String text = readme.readAsStringSync();
    final RegExpMatch? badge = _badge.firstMatch(text);
    if (badge != null && badge.group(0) == 'version-$version') {
      applied.add('README.md OK');
    } else if (check) {
      problems.add('README.md 徽章=${badge?.group(0) ?? '缺失'} != version-$version');
    } else {
      readme.writeAsStringSync(text.replaceFirst(_badge, 'version-$version'));
      applied.add('README.md -> version-$version');
    }
  }

  if (check) {
    for (final String line in applied) {
      stdout.writeln('  ${line.padRight(40)}OK');
    }
    for (final String problem in problems) {
      stdout.writeln('  ${problem.padRight(40)}MISMATCH');
    }
    stdout.writeln('${problems.isEmpty ? 'OK' : 'FAILED'} version=$version problems=${problems.length}');
    exit(problems.isEmpty ? 0 : 1);
  }

  // --dry-run：模拟执行，不实际写盘。
  if (dryRun) {
    stdout.writeln('DRY-RUN version=$version');
    for (final String line in applied) {
      stdout.writeln('  $line -> would be synced');
    }
    for (final String problem in problems) {
      stdout.writeln('  SKIP $problem');
    }
    stdout.writeln('DRY-RUN DONE version=$version applied=${applied.length} skipped=${problems.length}');
    exit(0);
  }

  for (final String line in applied) {
    stdout.writeln('SYNC $line');
  }
  for (final String problem in problems) {
    stderr.writeln('SKIP $problem');
  }
  stdout.writeln('DONE version=$version applied=${applied.length} skipped=${problems.length}');
  exit(0);
}
