/// gate_doc_numbers —— 文档里声明的事实数字必须与现场一致。
///
/// 起因：`gate_all` 从 9 个门禁长到 30 个，而 `docs/04`、`06`、`08`、`18`、`22`、
/// `ACCEPTANCE.md` 里**12 处仍写着 26**。改门禁时没人回头改文档，文档就成了
/// 过期的广告。
///
/// 这类漂移比错别字严重：读者按 `gates=26` 去核对，会以为少了 4 个门禁。
///
/// 现场重算的事实（不读任何缓存）：
///   · 门禁数   = `tool/gate_all.dart` 里 `_order` 的条目数
///   · 测试数   = `flutter test` 的 `+N:` 行
///   · 状态数   = `app/data/states/*.json`（非 _trace）
///   · 节点总数 = 各状态 JSON 的 nodes 长度之和
///   · sprite 引用 / 孤儿 / 迁移边 / clip / 材质 / lib 文件数
///
/// 豁免：`STATUS.md` / `PROGRESS.md` / `docs/16-更新日志.md` / `docs/PHASES.md`
/// 是**逐轮与逐阶段的历史记录**，写的是当时的值，不是当前值。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// 历史文件：里面的数字是「当时」的，不按当前值校验。
const Set<String> _historical = <String>{
  'STATUS.md',
  'PROGRESS.md',
  'docs/16-更新日志.md',
  'docs/PHASES.md',
};

/// 事实名 → 现场计算。
class Facts {
  Facts(this.values, {this.testsFailed = false});
  final Map<String, int> values;

  /// `flutter test` 是否未全绿。为真时不允许拿测试数去比对文档。
  final bool testsFailed;
}

Facts collectFacts(Directory root) {
  final Map<String, int> f = <String, int>{};

  // 门禁数
  final String allSrc =
      File('${root.path}/tool/gate_all.dart').readAsStringSync();
  final List<String> orderNames = RegExp(r"\('(gate_[a-z_]+)',")
      .allMatches(allSrc)
      .map((RegExpMatch m) => m.group(1)!)
      .toList();
  // 两个不同的量，别混成一个：
  //   · `gates`       = `_order` 的**条目数**（调用次数，现在 36）；
  //   · `gateScripts` = **不重复脚本数**（35，`gate_pixel` 被调用两次：
  //     一次 `--scene s1` 一次 `--scene s3`）。
  // 原来只有 `gates`，于是文档里「35 个门禁脚本」这类正确表述被当成
  // 过期数字报错——改门禁时把两个概念合并了。
  f['gates'] = orderNames.length;
  // 注意：这个 `gateScripts` 是**被 gate_all 调用的去重子门禁数**（34），
  // 与 `gate_acceptance` 输出的同名指标（35 = `tool/gate_*.dart` 文件数，
  // 含 `gate_all` 自己）差 1，差的就是 `gate_all`。两个指标各自的语义都对，
  // 但同名不同义——`ls tool/gate_*.dart` 35 个、被调用 34 个子门禁、
  // `_order` 里 36 项调用，三个数字都要能对上。
  f['gateScripts'] = orderNames.toSet().length;

  // 测试数：静态数 `test(` 不可靠——循环里写一次 `test(` 会跑多次。
  // 直接跑 `flutter test` 取 `+N:` 行，这是唯一权威的值。
  int tests = 0;
  bool testsFailed = false;
  try {
    final ProcessResult r = Process.runSync(
      'flutter',
      <String>['test', '--reporter=compact'],
      workingDirectory: root.path,
    );
    final String out = '${r.stdout}\n${r.stderr}';
    final RegExpMatch? m = RegExp(r'\+(\d+):\s*All tests passed').firstMatch(out);
    if (m != null) {
      tests = int.parse(m.group(1)!);
    } else if (r.exitCode != 0) {
      // 测试挂了：不能拿失败计数去比对文档，那会「碰巧通过」。
      // 本门禁的前提是测试全绿；不成立就直接报红，不猜。
      testsFailed = true;
    }
  } on Object {
    tests = 0;
  }
  f['tests'] = tests;

  // 状态与节点
  final Directory sd = Directory('${root.path}/app/data/states');
  int states = 0;
  int nodes = 0;
  if (sd.existsSync()) {
    for (final FileSystemEntity e in sd.listSync()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      final String base = e.uri.pathSegments.last;
      if (base.contains('_trace')) continue;
      states++;
      final Object? j = jsonDecode(e.readAsStringSync());
      if (j is Map<String, Object?>) {
        final Object? ns = j['nodes'];
        if (ns is List<Object?>) nodes += ns.length;
      }
    }
  }
  f['states'] = states;
  f['nodes'] = nodes;

  // sprite 引用与孤儿
  final Set<String> refs = <String>{};
  if (sd.existsSync()) {
    for (final FileSystemEntity e in sd.listSync()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      if (e.uri.pathSegments.last.contains('_trace')) continue;
      final Object? j = jsonDecode(e.readAsStringSync());
      if (j is! Map<String, Object?>) continue;
      final Object? ns = j['nodes'];
      if (ns is! List<Object?>) continue;
      for (final Object? n in ns) {
        if (n is! Map<String, Object?>) continue;
        final Object? img = n['img'];
        if (img is! Map<String, Object?>) continue;
        final Object? file = img['file'];
        if (file is String && file.isNotEmpty) {
          refs.add(file.split('/').last);
        }
      }
    }
  }
  f['sprites'] = refs.length;
  final Directory disk = Directory('${root.path}/app/assets/sprites');
  if (disk.existsSync()) {
    final Set<String> onDisk = disk
        .listSync()
        .whereType<File>()
        .map((File x) => x.uri.pathSegments.last)
        .where((String n) => n.endsWith('.png'))
        .toSet();
    f['orphans'] = onDisk.difference(refs).length;
  }

  // 迁移边
  final File fsm = File('${root.path}/app/data/fsm.json');
  if (fsm.existsSync()) {
    final Object? j = jsonDecode(fsm.readAsStringSync());
    if (j is Map<String, Object?> && j['edges'] is List<Object?>) {
      f['edges'] = (j['edges']! as List<Object?>).length;
    }
  }

  // clip 数
  final File clips = File('${root.path}/app/data/anim_clips.json');
  if (clips.existsSync()) {
    final Object? j = jsonDecode(clips.readAsStringSync());
    if (j is Map<String, Object?>) f['clips'] = j.length;
    if (j is List<Object?>) f['clips'] = j.length;
  }

  // 材质数
  final File mats = File('${root.path}/app/data/materials.json');
  if (mats.existsSync()) {
    final Object? j = jsonDecode(mats.readAsStringSync());
    if (j is List<Object?>) f['materials'] = j.length;
    if (j is Map<String, Object?> && j['materials'] is List<Object?>) {
      f['materials'] = (j['materials']! as List<Object?>).length;
    }
  }

  // lib 文件数
  final Directory lib = Directory('${root.path}/lib');
  if (lib.existsSync()) {
    f['libFiles'] = lib
        .listSync(recursive: true)
        .whereType<File>()
        .where((File x) => x.path.endsWith('.dart'))
        .length;
  }

  return Facts(f, testsFailed: testsFailed);
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_doc_numbers');
  final Directory root = repoRoot();
  final Facts facts = collectFacts(root);

  /// (事实名, 正则, 允许的偏差说明)
  final List<(String, RegExp)> patterns = <(String, RegExp)>[
    ('gates', RegExp(r'gates=(\d+)')),
    // 「N 个门禁脚本」说的是脚本数，不是调用次数——用负向断言挡掉。
    ('gateScripts', RegExp(r'(\d+)\s*个门禁脚本')),
    // 英文措辞此前完全不校验：`README_EN.md` 里写着 `187 tests`（现场 225）
    // 与 `30 gates`（现场 34 个脚本），`gate_doc_numbers` 照样报
    // `ok: true numbersChecked=32 全部一致`——中文正则匹配不到英文。
    // 实测把 `187` 改成 `999` 仍然 PASS。
    ('tests', RegExp(r'(\d+)\s+tests')),
    ('gateScripts', RegExp(r'(\d+)\s+gate scripts')),
    ('gates', RegExp(r'(\d+)\s+gate invocations')),
    ('gates', RegExp(r'(\d+)\s*个门禁(?!脚本)')),
    ('tests', RegExp(r'\+(\d+):\s*All tests')),
    ('tests', RegExp(r'(\d+)\s*个测试')),
    ('states', RegExp(r'states=(\d+)')),
    ('edges', RegExp(r'edges=(\d+)')),
    ('sprites', RegExp(r'traced=(\d+)')),
    ('orphans', RegExp(r'orphans=(\d+)')),
    ('libFiles', RegExp(r'(\d+)\s*个\s*lib\s*文件')),
  ];

  final List<File> files = <File>[];
  final Directory docsDir = Directory('${root.path}/docs');
  if (docsDir.existsSync()) {
    files.addAll(docsDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.md')));
  }
  for (final String name in <String>['README.md', 'README_EN.md', 'THIRD-PARTY.md']) {
    final File f = File('${root.path}/$name');
    if (f.existsSync()) files.add(f);
  }

  final List<String> failures = <String>[];
  int checked = 0;
  int docsScanned = 0;

  for (final File f in files) {
    final String rel = f.path.substring(root.path.length + 1);
    if (_historical.contains(rel)) continue;
    docsScanned++;
    final List<String> lines = f.readAsLinesSync();
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      for (final (String fact, RegExp re) in patterns) {
        final int? truth = facts.values[fact];
        if (truth == null) continue;
        for (final RegExpMatch m in re.allMatches(line)) {
          final int? claimed = int.tryParse(m.group(1)!);
          if (claimed == null) continue;
          checked++;
          if (claimed != truth) {
            failures.add('$rel:${i + 1} 声明 $fact=$claimed，现场为 $truth');
          }
        }
      }
    }
  }

  if (facts.testsFailed) {
    failures.insert(0, 'flutter test 未全绿，无法确认测试数（不许拿失败计数比对文档）');
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'docsScanned': docsScanned,
      'numbersChecked': checked,
      'gates': facts.values['gates'],
      'tests': facts.values['tests'],
      'states': facts.values['states'],
      'nodes': facts.values['nodes'],
      'sprites': facts.values['sprites'],
      'orphans': facts.values['orphans'],
    },
    detail: ok
        ? '文档内 $checked 个事实数字全部与现场一致（扫 $docsScanned 份，'
            '历史文件豁免 ${_historical.length} 份）'
        : failures.take(6).join('; '),
  );
}
