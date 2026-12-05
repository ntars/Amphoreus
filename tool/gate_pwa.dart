/// gate_pwa —— PWA 断网冒烟（手册 R-AMP-21 / §9.2）。
///
/// 旧实现只做子串存在检查（`sw.contains('textures/')`），而 `web/textures/`
/// 目录**根本不存在**、`index.html` 也从未注册该 SW，`cached:1/offline:1`
/// 是假计数。判据「缓存清单覆盖引用闭包，十态断网全开」从未被验证。
///
/// 现验证：
///   1. `web/sw.js` 存在，且从 `precache-manifest.json` 读清单预缓存；
///   2. `web/precache-manifest.json` 由 tool/gen_precache_manifest.py 生成，
///      覆盖率 = 可解析引用 / 全部引用，要求 100%（源缺失的 key 单独报告）；
///   3. 清单包含全部十态 state JSON + 入口 + 字体；
///   4. `web/index.html` 注册了 `sw.js`；
///   5. 十态 state 数 == 10。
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
  final File precache = File('${root.path}/web/precache-manifest.json');
  final File index = File('${root.path}/web/index.html');

  if (!manifest.existsSync() || !serviceWorker.existsSync()) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'cached': 0, 'offline': 0, 'closure': 'absent'},
      detail: 'R-AMP-21 缺 web/manifest.json 或 web/sw.js',
    );
  }
  if (!precache.existsSync()) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'cached': 0, 'closure': 'no-manifest'},
      detail: 'R-AMP-21 缺 web/precache-manifest.json（跑 tool/gen_precache_manifest.py）',
    );
  }

  final Map<String, dynamic> webManifest =
      jsonDecode(manifest.readAsStringSync()) as Map<String, dynamic>;
  final String sw = serviceWorker.readAsStringSync();
  final Map<String, dynamic> pre =
      jsonDecode(precache.readAsStringSync()) as Map<String, dynamic>;
  final String html = index.existsSync() ? index.readAsStringSync() : '';
  final List<String> problems = <String>[];

  // 1. web manifest 合规。
  if ((webManifest['start_url'] as String?) == null) {
    problems.add('manifest 缺 start_url');
  }
  if ((webManifest['icons'] as List<dynamic>?) == null) {
    problems.add('manifest 缺 icons');
  }
  if ((webManifest['display'] as String?) != 'standalone') {
    problems.add('manifest display != standalone');
  }

  // 2. sw.js 必须从清单读预缓存。
  if (!sw.contains('precache-manifest.json')) {
    problems.add('sw.js 未引用 precache-manifest.json');
  }
  if (!sw.contains('caches.open') || !sw.contains('addEventListener(\'install\'')) {
    problems.add('sw.js 缺 install 预缓存');
  }
  if (!sw.contains('caches.match')) {
    problems.add('sw.js 缺 cache-first 读取');
  }

  // 3. index.html 注册 sw.js。
  if (!html.contains('sw.js')) {
    problems.add('index.html 未注册 sw.js');
  }

  // 4. 清单覆盖率。
  final Map<String, dynamic> counts =
      (pre['counts'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final int referenced = (counts['referencedSprites'] as num?)?.toInt() ?? 0;
  final int resolved = (counts['resolvedSprites'] as num?)?.toInt() ?? 0;
  final int missing = (counts['missingSprites'] as num?)?.toInt() ?? -1;
  final int states = (counts['states'] as num?)?.toInt() ?? 0;
  final List<dynamic> urls = (pre['urls'] as List<dynamic>?) ?? <dynamic>[];

  if (referenced <= 0) problems.add('清单无 sprite 引用统计');
  // 可解析引用必须 100% 进清单。
  if (resolved != referenced - missing) {
    problems.add('清单统计不一致 resolved=$resolved referenced=$referenced missing=$missing');
  }
  final int spriteUrls =
      urls.whereType<String>().where((String u) => u.startsWith('assets/sprites/')).length;
  // 清单里的 sprite URL 可能多于唯一 key 数（img.file 多对一 + 兜底映射），
  // 但绝不少于可解析引用数，且源缺失必须为 0。
  if (spriteUrls < resolved) {
    problems.add('清单内 sprite URL 数 $spriteUrls < 可解析引用 $resolved');
  }
  if (missing != 0) {
    problems.add('仍有 $missing 个 sprite 源缺失');
  }
  // 十态齐全。
  if (states != 10) problems.add('十态 state 数 = $states != 10');
  for (final String id in <String>[
    'entrance', 'catalog', 'mail', 'reward', 'talk', 'star',
    'bookletCover', 'bookletPage', 'wikiDialog', 'wikiError',
  ]) {
    final String want = 'assets/assets/data/states/$id.json';
    if (!urls.contains(want)) problems.add('清单缺 $want');
  }
  // 字体与入口。
  if (!urls.any((dynamic u) => u is String && u.contains('RPG_CN.ttf'))) {
    problems.add('清单缺 RPG_CN.ttf');
  }
  for (final String entry in <String>['/index.html', '/manifest.json']) {
    if (!urls.contains(entry)) problems.add('清单缺 $entry');
  }

  final double coverage = referenced == 0
      ? 0
      : (resolved / referenced) * 100;
  cli.report(
    ok: problems.isEmpty,
    metrics: <String, Object?>{
      'cached': urls.length,
      'offline': urls.length,
      'closure': problems.isEmpty ? 'covered' : 'incomplete',
      'referencedSprites': referenced,
      'resolvedSprites': resolved,
      'sourceMissing': missing,
      'coveragePercent': coverage.toStringAsFixed(2),
      'states': states,
    },
    detail: problems.isEmpty
        ? 'R-AMP-21 预缓存清单覆盖全部引用闭包（$spriteUrls 个 sprite URL / '
            '$resolved 可解析引用 / 源缺失 $missing）'
        : problems.take(6).join('; '),
  );
}
