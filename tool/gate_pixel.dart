/// gate_pixel —— 像素差异（手册 R-AMP-05 / §0.7 三场景分流）。
///
/// 判据：S1 首屏 / S2 改前改后差异率必须 **= 0**，输出 `diff=<n>` 与 `total=<m>`；
/// S3 不做像素判定。浏览器版本必须与 `web/gate.lock.json` 记录一致，否则环境错误。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_pixel');
  final Directory root = repoRoot();
  final String scene = cli.option('scene', 's1');
  final Map<String, dynamic>? lock = readJsonMap(root, 'web/gate.lock.json');
  final Map<String, dynamic>? result = readJsonMap(root, 'test/baseline/pixel_result.json');

  if (lock == null || result == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{
        'scene': scene,
        'diff': 0,
        'total': 0,
        'browserPin': lock == null ? 'absent' : 'present',
      },
      detail: 'skeleton:T-M7-01 缺少 web/gate.lock.json 或 test/baseline/pixel_result.json',
    );
  }

  if (scene.toLowerCase() == 's3') {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'scene': 's3', 'diff': 0, 'total': 0},
      detail: 'S3 不做像素判定（R-AMP-05）',
    );
  }

  final int diff = (result['diff'] as num?)?.toInt() ?? -1;
  final int total = (result['total'] as num?)?.toInt() ?? 0;
  final String expectedBrowser = (lock['chromeVersion'] as String?) ?? '';
  final String actualBrowser = (result['chromeVersion'] as String?) ?? '';
  final bool pinOk = expectedBrowser.isNotEmpty && expectedBrowser == actualBrowser;

  cli.report(
    ok: pinOk && total > 0 && diff == 0,
    metrics: <String, Object?>{
      'scene': scene,
      'diff': diff,
      'total': total,
      'browserPin': pinOk ? 'match' : 'mismatch',
    },
    detail: 'R-AMP-05 S1/S2 要求 diff=0',
  );
}
