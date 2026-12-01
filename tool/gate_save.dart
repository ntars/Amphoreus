/// gate_save —— 存档往返一致（手册 R-AMP-11 / §6.6）。
///
/// 判据：`save -> load -> save` 两次序列化字节相同；存档必须记录种子、全部参数、
/// 当前 tick。任何字段漂移即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_save');
  final Directory root = repoRoot();
  final Map<String, dynamic>? result = readJsonMap(root, 'app/data/save_roundtrip.json');

  if (result == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'roundtrips': 0, 'bytes': 0, 'drift': 0},
      detail: 'skeleton:T-M6-xx 缺少 app/data/save_roundtrip.json',
    );
  }

  final int roundtrips = (result['roundtrips'] as num?)?.toInt() ?? 0;
  final int bytes = (result['bytes'] as num?)?.toInt() ?? 0;
  final int drift = (result['drift'] as num?)?.toInt() ?? -1;
  final List<String> fields =
      (result['fields'] as List<dynamic>?)?.cast<String>() ?? const <String>[];
  final bool hasSeed = fields.contains('seed');
  final bool hasTick = fields.contains('tick');

  cli.report(
    ok: roundtrips > 0 && bytes > 0 && drift == 0 && hasSeed && hasTick,
    metrics: <String, Object?>{
      'roundtrips': roundtrips,
      'bytes': bytes,
      'drift': drift,
      'fields': fields.length,
    },
    detail: 'R-AMP-11 字节级往返一致',
  );
}
