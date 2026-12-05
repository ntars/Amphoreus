/// gate_save —— 存档往返一致（R-AMP-11 / 手册 §6.6）。
///
/// 旧实现读 `app/data/save_roundtrip.json` 里写死的 `drift:0 / bytes:1024`，
/// 从未真的做 save→load→save。现改为现场验证（tool/verify_save.py）：
///   1. 跑模拟到 midTick 存档 → 字节级往返一致；
///   2. 从读档恢复继续到 endTick，结局与「不存档直接跑」相同；
///   3. 篡改 checksum / seedHash 必须被 validate() 检出。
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
    <String>['${root.path}/tool/verify_save.py', '--json'],
    workingDirectory: root.path,
  );
  final String out = (result.stdout as String).trim();
  if (out.isNotEmpty) stdout.writeln(out);
  final String err = (result.stderr as String).trim();
  if (err.isNotEmpty) stderr.writeln(err);
  exit(result.exitCode);
}
