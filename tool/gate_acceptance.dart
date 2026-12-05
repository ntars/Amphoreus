/// gate_acceptance —— R-AMP-18（验收命令哈希台账）。
///
/// 手册 0A.6 的机制是「改门禁/基准图必须同时在 `ACCEPTANCE.log` 追加理由」，
/// 判定命令 `dart run tool/acceptance.dart --verify` 退出 0。
///
/// 但 `gate_all` **从不调用它**——改掉任何一个门禁脚本或基准图，总门禁照样
/// 全绿。这正是本机制要防的事（「改测试而不是改代码」「直接覆盖基准图」），
/// 不挂进总门禁等于没挂。本门禁包装它，并额外自查台账规模：
///
///   · `files` 必须 ≥ 门禁脚本数（`tool/gate_*.dart` 计数），防止台账被
///     缩水成一两条后仍然「OK」；
///   · `problems` 必须为 0。
library;

import 'dart:io';

import 'lib/gate_io.dart';

/// 台账必须覆盖 `lib/`——这是 R-AMP-18 的落点。
///
/// 之前台账只登记 `tool/` + `test/` + 基准图，**产品本体一个文件都没有**。
/// 实测：往 `lib/stage/stage.dart` 追加一行注释，`--verify` 照样 exit=0；
/// 把 `lib/sim/prng.dart` 的 `0xFFFFFFFF` 改掉也一样无感。
/// 而 `tool/` 里改一个字节立刻红——保护最严的是"量尺"，不是"被量的东西"。
///
/// 这条门禁查两件事：
///   1. `acceptance.dart` 的封存范围里含 `lib`;
///   2. 台账里确实有 `lib/**.dart` 的条目。
List<String> _checkLibSealed(Directory root) {
  final List<String> problems = <String>[];
  final File acc = File('${root.path}/tool/acceptance.dart');
  if (!acc.existsSync()) return <String>['tool/acceptance.dart 不存在'];
  final String src = acc.readAsStringSync();
  if (!src.contains("lib'") && !src.contains('libDir')) {
    problems.add('acceptance.dart 的封存范围不含 lib/：产品本体改动能无痕通过 '
        '--verify（R-AMP-18）');
  }
  final File ledger = File('${root.path}/ACCEPTANCE.sha256');
  if (!ledger.existsSync()) return problems..add('ACCEPTANCE.sha256 不存在');
  final int libRows = ledger
      .readAsLinesSync()
      .where((String l) => l.contains('lib/') && l.contains('.dart'))
      .length;
  if (libRows == 0) {
    problems.add('台账里没有 lib/**.dart 条目：产品本体未纳入验收记录');
  }
  return problems;
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_acceptance');
  final Directory root = repoRoot();
  final File script = File('${root.path}/tool/acceptance.dart');
  final File ledger = File('${root.path}/ACCEPTANCE.sha256');
  if (!script.existsSync() || !ledger.existsSync()) {
    cli.environmentError('缺少 tool/acceptance.dart 或 ACCEPTANCE.sha256');
  }

  final ProcessResult result = Process.runSync(
    Platform.resolvedExecutable,
    <String>['run', script.path, '--verify'],
    workingDirectory: root.path,
  );
  final String out = '${result.stdout}${result.stderr}';

  int files = 0;
  int problems = -1;
  for (final String line in out.split('\n')) {
    final RegExpMatch? m =
        RegExp(r'^(OK|FAILED)\s+files=(\d+)\s+problems=(\d+)').firstMatch(line.trim());
    if (m != null) {
      files = int.parse(m.group(2)!);
      problems = int.parse(m.group(3)!);
    }
  }

  // 台账规模必须覆盖全部门禁脚本。
  final int gateScripts = Directory('${root.path}/tool')
      .listSync()
      .whereType<File>()
      .where((File f) {
        final String name = f.uri.pathSegments.last;
        return name.startsWith('gate_') && name.endsWith('.dart');
      })
      .length;

  final List<String> failed = <String>[];
  if (result.exitCode != 0) failed.add('acceptance --verify 退出 ${result.exitCode}');
  if (problems != 0) failed.add('problems=$problems');
  if (files < gateScripts) {
    failed.add('台账登记 $files 项 < 门禁脚本 $gateScripts 个（台账缩水）');
  }
  // 把具体违规行带出来，便于定位。
  final List<String> dirty = out
      .split('\n')
      .map((String l) => l.trim())
      .where((String l) => l.endsWith('MODIFIED (未登记)') || l.endsWith('NEW (未登记)') || l.endsWith('MISSING'))
      .take(4)
      .toList();
  failed.addAll(dirty);

  // 台账必须覆盖产品本体（见 `_checkLibSealed` 的说明）。
  final File ledgerHash = File('${root.path}/ACCEPTANCE.sha256');
  final int libRows = ledgerHash.existsSync()
      ? ledgerHash
          .readAsLinesSync()
          .where((String l) => l.contains('lib/') && l.contains('.dart'))
          .length
      : 0;
  final List<String> libProblems = _checkLibSealed(root);
  failed.addAll(libProblems);

  final bool ok = failed.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'files': files,
      'gateScripts': gateScripts,
      'problems': problems,
      'libRows': libRows,
    },
    detail: ok
        ? 'R-AMP-18 台账 $files 项全部一致（覆盖 $gateScripts 个门禁脚本 + '
            '基准图 + $libRows 个 lib 文件）'
        : failed.join('; '),
  );
}
