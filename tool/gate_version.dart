/// gate_version —— R-AMP-02（版本号单一源）。
///
/// 手册 0A.1 的机器判定是 `dart run tool/sync_version.dart --check` 退出 0，
/// 但该命令**从未被 `gate_all` 调用**——改坏版本号不会让总门禁失败。
/// 本门禁包装它：真跑 `--check`，并把 `problems` 报成结构化指标。
///
/// 同时校验 `pubspec.yaml` 的 `version` 确实是唯一源：`sync_version.dart`
/// 逐文件比对的清单不能为空（否则「零文件一致」也能算通过）。
library;

import 'dart:io';

import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_version');
  final Directory root = repoRoot();
  final File script = File('${root.path}/tool/sync_version.dart');
  if (!script.existsSync()) {
    cli.environmentError('缺少 tool/sync_version.dart');
  }

  final ProcessResult result = Process.runSync(
    Platform.resolvedExecutable,
    <String>['run', script.path, '--check'],
    workingDirectory: root.path,
  );
  final String out = '${result.stdout}${result.stderr}';

  // 解析 `OK version=0.0.1 problems=0` / `FAILED version=... problems=1`。
  String version = '';
  int problems = -1;
  int checkedFiles = 0;
  for (final String line in out.split('\n')) {
    final RegExpMatch? head =
        RegExp(r'^(OK|FAILED)\s+version=(\S+)\s+problems=(\d+)').firstMatch(line.trim());
    if (head != null) {
      version = head.group(2)!;
      problems = int.parse(head.group(3)!);
    }
    // 逐文件行：`  lib/app.dart OK  OK`，含 `!= ` 的是不一致项。
    if (RegExp(r'\S\.(dart|md|json|xml|webmanifest)\s').hasMatch(line)) {
      checkedFiles++;
    }
  }

  // pubspec.yaml 必须真有 version 行。
  final File pubspec = File('${root.path}/pubspec.yaml');
  String pubspecVersion = '';
  if (pubspec.existsSync()) {
    for (final String line in pubspec.readAsLinesSync()) {
      final RegExpMatch? m = RegExp(r'^version:\s*(\S+)').firstMatch(line);
      if (m != null) {
        pubspecVersion = m.group(1)!;
        break;
      }
    }
  }

  final List<String> failed = <String>[];
  if (result.exitCode != 0) failed.add('sync_version --check 退出 ${result.exitCode}');
  if (problems != 0) failed.add('problems=$problems');
  if (version.isEmpty) failed.add('未解析到版本号');
  if (pubspecVersion.isEmpty) failed.add('pubspec.yaml 缺 version');
  if (pubspecVersion.isNotEmpty && version.isNotEmpty && pubspecVersion != version) {
    failed.add('pubspec=$pubspecVersion 与 check=$version 不一致');
  }
  if (checkedFiles == 0) failed.add('未比对任何文件（清单为空）');

  final bool ok = failed.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'version': version,
      'pubspecVersion': pubspecVersion,
      'checkedFiles': checkedFiles,
      'problems': problems,
    },
    detail: ok
        ? 'R-AMP-02 版本单一源：pubspec.yaml $version，$checkedFiles 个镜像文件一致'
        : failed.join('; '),
  );
}
