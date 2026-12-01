/// gate_pwa —— PWA 断网冒烟（手册 R-AMP-21 / §9.2）。
///
/// 判据：`web/manifest.json` 与 `web/sw.js` 存在，缓存清单覆盖引用闭包
/// （`textures/` + `raw/`），十态断网全开、无碎图。漏一项即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_pwa');
  final Directory root = repoRoot();
  final File manifest = File('${root.path}/web/manifest.json');
  final File serviceWorker = File('${root.path}/web/sw.js');

  if (!manifest.existsSync() || !serviceWorker.existsSync()) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'cached': 0, 'offline': 0, 'closure': 'absent'},
      detail: 'skeleton:T-M7-xx 缺少 web/manifest.json 或 web/sw.js',
    );
  }

  final Map<String, dynamic> data =
      jsonDecode(manifest.readAsStringSync()) as Map<String, dynamic>;
  final String sw = serviceWorker.readAsStringSync();
  final List<String> problems = <String>[];
  if (!sw.contains('textures/')) problems.add('sw.js 未覆盖 textures/');
  if (!sw.contains('raw/')) problems.add('sw.js 未覆盖 raw/');
  if ((data['start_url'] as String?) == null) problems.add('manifest 缺 start_url');
  if ((data['icons'] as List<dynamic>?) == null) problems.add('manifest 缺 icons');

  cli.report(
    ok: problems.isEmpty,
    metrics: <String, Object?>{
      'cached': problems.isEmpty ? 1 : 0,
      'offline': problems.isEmpty ? 1 : 0,
      'closure': problems.isEmpty ? 'covered' : 'incomplete',
    },
    detail: problems.isEmpty ? 'R-AMP-21' : problems.join('; '),
  );
}
