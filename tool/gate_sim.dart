/// gate_sim —— 判据 8/9 现场模拟确定性门禁的 Dart 包装器。
///
/// 实际模拟与验证在 tool/gate_sim.py（跑 lib/sim 真实 PRNG + world 推进，
/// 验证同种子 100 次同哈希、倍速无关、无参数写入路径）。包装器把它的 JSON
/// 透传给 gate_all。
///
/// 退出码：0 通过 / 1 失败 / 2 环境未就绪。
library;

import 'dart:io';

import 'lib/gate_io.dart';

Future<void> main(List<String> args) async {
  final Directory root = repoRoot();
  final String python = Platform.environment['PYTHON'] ?? 'python3';
  final ProcessResult result = await Process.run(
    python,
    <String>[
      '${root.path}/tool/gate_sim.py',
      '--json',
      '--runs', '100',
      '--ticks', '200',
    ],
    workingDirectory: root.path,
  );
  final String stdoutText = (result.stdout as String).trim();
  if (stdoutText.isNotEmpty) stdout.writeln(stdoutText);
  final String stderrText = (result.stderr as String).trim();
  if (stderrText.isNotEmpty) stderr.writeln(stderrText);
  exit(result.exitCode);
}
