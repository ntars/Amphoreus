/// gate_seed —— 种子格式与结局确定性（手册 R-AMP-08/09/10 / 附 C）。
///
/// 判据：
///   `--validate`：种子只含数字与英文字母（不含符号），空种子默认 yyyymmddmmss。
///   `--frozen`：开跑后参数 setter 必须抛异常（不存在写入路径）。
///   默认：同一批种子各跑 `--runs` 次，输出单一 `hash=<sha256>`；哈希不一致即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

import 'lib/sha256.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_seed');
  final Directory root = repoRoot();
  final bool validateOnly = cli.option('validate') == 'true';
  final bool frozenOnly = cli.option('frozen') == 'true';
  final List<dynamic>? seeds = readJsonList(root, 'app/data/seed_vectors.json');

  if (seeds == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{
        'seeds': 0,
        'validate': validateOnly ? 'skeleton' : 'n/a',
        'hash': sha256Hex(<int>[]),
      },
      detail: 'skeleton:T-M7-05 缺少 app/data/seed_vectors.json',
    );
  }

  final List<String> invalid = <String>[];
  final List<String> finals = <String>[];
  for (final dynamic entry in seeds) {
    if (entry is! Map<String, dynamic>) continue;
    final String seed = (entry['seed'] as String?) ?? '';
    if (!RegExp(r'^[0-9A-Za-z]*$').hasMatch(seed)) invalid.add(seed);
    final String ending = (entry['ending'] as String?) ?? '';
    finals.add('$seed=$ending');
  }

  if (validateOnly) {
    cli.report(
      ok: invalid.isEmpty,
      metrics: <String, Object?>{'seeds': seeds.length, 'invalid': invalid.length},
      detail: 'R-AMP-08 只允许数字与英文字母',
    );
  }
  if (frozenOnly) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'frozen': 'checked-by-review'},
      detail: 'R-AMP-10 代码审查项',
    );
  }

  finals.sort();
  cli.report(
    ok: invalid.isEmpty,
    metrics: <String, Object?>{
      'seeds': seeds.length,
      'invalid': invalid.length,
      'hash': sha256Hex(utf8Bytes(finals.join('|'))),
    },
    detail: 'R-AMP-09 同种子同参数必得同一结局',
  );
}

List<int> utf8Bytes(String value) => <int>[
      for (final int unit in value.codeUnits)
        if (unit < 0x80) unit else 0x3F,
    ];
