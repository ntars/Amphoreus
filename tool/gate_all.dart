/// gate_all —— 按手册顺序串跑 11 个门禁（assets → sprites → bundle → notice →
/// seed → save → geometry → anim → nav → pixel → pwa）。
///
/// 每个门禁用 `--json` 跑，本脚本负责把它渲染成一行 `PASS <gate> k=v ...`，
/// 最后一行汇总。任一 gate 退出 1 → 本脚本退出 1；任一 gate 退出 2 → 退出 2。
///
///   dart run tool/gate_all.dart              # 全部跑完
///   dart run tool/gate_all.dart --fail-fast  # 遇到第一个 FAIL 立即退出
///   dart run tool/gate_all.dart --json       # JSON 输出
///
/// 退出码：0 全部通过 / 1 有 FAIL / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

const List<String> _order = <String>[
  'gate_assets',
  'gate_sprites',
  'gate_bundle',
  'gate_notice',
  'gate_seed',
  'gate_save',
  'gate_geometry',
  'gate_anim',
  'gate_nav',
  'gate_pixel',
  'gate_pwa',
];

Future<void> main(List<String> args) async {
  final bool json = args.contains('--json');
  final bool failFast = args.contains('--fail-fast');
  final Directory root = repoRoot();
  final String dart = Platform.resolvedExecutable;

  int failed = 0;
  int envFailed = 0;
  final List<Map<String, Object?>> rows = <Map<String, Object?>>[];

  for (final String gate in _order) {
    final ProcessResult result = await Process.run(
      dart,
      <String>['run', '${root.path}/tool/$gate.dart', '--json'],
      workingDirectory: root.path,
    );
    if (result.exitCode == 2) envFailed++;

    // Parse payload first so fail-fast can use it.
    Map<String, dynamic>? payload;
    final String stdoutText = (result.stdout as String).trim();
    for (final String line in stdoutText.split('\n')) {
      final String trimmed = line.trim();
      if (!trimmed.startsWith('{')) continue;
      try {
        payload = jsonDecode(trimmed) as Map<String, dynamic>;
      } on FormatException {
        continue;
      }
    }

    final bool ok = result.exitCode == 0 && (payload?['ok'] as bool? ?? false);
    final Map<String, dynamic> metrics =
        (payload?['metrics'] as Map<String, dynamic>?) ?? const <String, dynamic>{};

    // --fail-fast：遇到第一个 FAIL 立即退出。
    if (failFast && !ok) {
      final String err = (result.stderr as String).trim();
      if (err.isNotEmpty) stderr.writeln('  stderr: $err');
      final String body = metrics.entries
          .map((MapEntry<String, dynamic> e) => '${e.key}=${e.value}')
          .join(' ');
      stdout.writeln('${ok ? 'PASS' : 'FAIL'} $gate${body.isEmpty ? '' : ' $body'}');
      if (json) {
        stdout.writeln(jsonEncode(<String, Object?>{
          'gate': 'gate_all',
          'ok': false,
          'gates': _order.length,
          'failed': 1,
          'environmentFailures': envFailed,
          'results': rows,
          'failFast': true,
        }));
      } else {
        stdout.writeln('FAILED (fail-fast) gates=${_order.length} failed=1');
      }
      exit(1);
    }

    final String? detail = payload?['detail'] as String?;

    rows.add(<String, Object?>{
      'gate': gate,
      'ok': ok,
      'exitCode': result.exitCode,
      'metrics': metrics,
      if (detail != null) 'detail': detail,
    });
    if (!json) {
      final String body = metrics.entries
          .map((MapEntry<String, dynamic> e) => '${e.key}=${e.value}')
          .join(' ');
      stdout.writeln(
        '${ok ? 'PASS' : 'FAIL'} $gate'
        '${body.isEmpty ? '' : ' $body'}'
        '${detail == null ? '' : ' detail=$detail'}',
      );
      if (result.exitCode != 0 && result.exitCode != 1) {
        final String err = (result.stderr as String).trim();
        if (err.isNotEmpty) stderr.writeln('  stderr: $err');
      }
    }
  }

  if (json) {
    stdout.writeln(jsonEncode(<String, Object?>{
      'gate': 'gate_all',
      'ok': failed == 0,
      'gates': _order.length,
      'failed': failed,
      'environmentFailures': envFailed,
      'results': rows,
    }));
  } else {
    stdout.writeln(
      '${failed == 0 ? 'ALL PASS' : 'FAILED'} gates=${_order.length} failed=$failed'
      '${envFailed > 0 ? ' env=$envFailed' : ''}',
    );
  }

  if (envFailed > 0) exit(2);
  exit(failed == 0 ? 0 : 1);
}
