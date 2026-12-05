/// gate_anim_curves —— 判据 5 现场重采样误差门禁的 Dart 包装器。
///
/// 实际计算在 tool/verify_anim_curves.py：从原始 `build/clips/*.json`
/// （含 Unity inSlope/outSlope）现场算 Hermite 真值，对比项目
/// `app/data/anim/clips/*.json` 经 Hermite 插值后的值，逐 clip 取最大误差。
/// 替代旧 `anim_clips.json` 里写死的 `maxError: 0.0`。
///
/// 退出码：0 通过 / 1 失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

Future<void> main(List<String> args) async {
  final Directory root = repoRoot();
  final String python = Platform.environment['PYTHON'] ?? 'python3';
  final ProcessResult result = await Process.run(
    python,
    <String>['${root.path}/tool/verify_anim_curves.py', '--json', '--threshold', '0.1'],
    workingDirectory: root.path,
  );
  final String out = (result.stdout as String).trim();

  // 现场重算的 `verified` 数必须与 `anim_clips.json` 里 `verifyStatus=='verified'`
  // 的条数一致，否则说明那份数据过期了（源变了没重跑 `--write`）。
  //
  // 这不是多余的：`gate_anim` 读的是 `anim_clips.json` 的 `verifyStatus`，
  // 而真值来自本脚本的现场重算。两者一旦漂移，`gate_anim` 就在拿旧账
  // 报新情况——「已验证 39 个」可能早就不成立。
  String drift = '';
  try {
    final Map<String, Object?> v =
        jsonDecode(out) as Map<String, Object?>;
    final Object? mv = v['metrics'];
    final int liveVerified =
        mv is Map<String, Object?> ? ((mv['comparedClips'] as num?)?.toInt() ?? 0) : 0;
    final File summary = File('${root.path}/app/data/anim_clips.json');
    int labeled = 0;
    if (summary.existsSync()) {
      final Object? doc = jsonDecode(summary.readAsStringSync());
      if (doc is List<Object?>) {
        for (final Object? row in doc) {
          if (row is Map<String, Object?> && row['verifyStatus'] == 'verified') {
            labeled++;
          }
        }
      }
    }
    if (labeled != liveVerified) {
      drift = '`anim_clips.json` 标了 $labeled 个 verified，现场重算是 $liveVerified 个：'
          '数据过期，跑 `python3 tool/verify_anim_curves.py --write` 重算。';
    }
  } on Object catch (e) {
    drift = '交叉校验失败：$e';
  }

  if (out.isNotEmpty) stdout.writeln(out);
  final String err = (result.stderr as String).trim();
  if (err.isNotEmpty) stderr.writeln(err);
  if (drift.isNotEmpty) {
    stderr.writeln('FAIL gate_anim_curves $drift');
    exit(1);
  }
  exit(result.exitCode);
}
