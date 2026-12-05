/// gate_font_glyphs —— 判据 4 字形覆盖门禁的 Dart 包装器。
///
/// 实际 cmap 比对在 tool/gate_font_glyphs.py（fontTools 读 RPG_CN.ttf 的 cmap，
/// 与十态 text.content 字符并集比对）。包装器只负责把 Python 的 JSON 输出
/// 原样透传，让 gate_all 能把它当普通 dart 门禁串跑。
///
/// 退出码：0 全通过 / 1 有缺字形 / 2 环境未就绪。
library;

import 'dart:io';

import 'lib/gate_io.dart';

Future<void> main(List<String> args) async {
  final Directory root = repoRoot();
  final String python = Platform.environment['PYTHON'] ?? 'python3';
  final ProcessResult result = await Process.run(
    python,
    <String>['${root.path}/tool/gate_font_glyphs.py', '--json'],
    workingDirectory: root.path,
  );

  final String stdoutText = (result.stdout as String).trim();
  if (stdoutText.isNotEmpty) stdout.writeln(stdoutText);
  final String stderrText = (result.stderr as String).trim();
  if (stderrText.isNotEmpty) stderr.writeln(stderrText);
  exit(result.exitCode);
}
