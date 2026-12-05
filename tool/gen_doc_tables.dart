/// gen_doc_tables —— 由 `build/frame_profile.json` 生成文档里的实测表格。
///
/// 起因：`docs/STATES.md`、`docs/FRAME.md`、`docs/12-性能表现.md` 各自手抄了一份
/// 十态数据。节点数是确定的（336/457/342…全对），但**耗时列全过时**：
/// 文档写 `reward 3.95ms`、`catalog 1.24ms`、`entrance 0.87ms`，
/// 而现场是 `4.687 / 3.795 / 2.234`。
///
/// 根因不是「忘了更新」，是**耗时本来就会漂**——它是测量结果，机器负载一变就变。
/// 手抄一份写进文档，注定过期。
///
/// 做法：表格由本脚本从 `build/frame_profile.json` 生成，写在标记区间内：
///
/// ```
/// <!-- BEGIN:generated states-table -->
/// ... 生成内容 ...
/// <!-- END:generated -->
/// ```
///
/// 生成内容带采样时间戳，明确「这是一次快照」。
/// `gate_doc_tables` 校验区间内的**确定性列**（节点/贴图/tiled/sliced/filled）
/// 与现场完全一致；耗时列不做精确校验（它每次跑都不同）。
///
/// 用法：
///   dart run tool/gen_doc_tables.dart          # 打印将写入的内容
///   dart run tool/gen_doc_tables.dart --write  # 实际写盘
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

class StateRow {
  StateRow(this.state, this.nodes, this.images, this.tiled, this.sliced,
      this.filled, this.medianMs, this.rootId);
  final String state;
  final int nodes;
  final int images;
  final int tiled;
  final int sliced;
  final int filled;
  final double medianMs;
  final String rootId;
}

List<StateRow> loadRows(Directory root) {
  final File f = File('${root.path}/build/frame_profile.json');
  if (!f.existsSync()) return <StateRow>[];
  final Object? j = jsonDecode(f.readAsStringSync());
  if (j is! Map<String, Object?>) return <StateRow>[];
  final Object? st = j['states'];
  if (st is! List<Object?>) return <StateRow>[];

  // rootId 与「带图/带文本」需要读状态 JSON
  final Map<String, Map<String, Object?>> raw = <String, Map<String, Object?>>{};
  final Directory sd = Directory('${root.path}/app/data/states');
  if (sd.existsSync()) {
    for (final FileSystemEntity e in sd.listSync()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      if (e.uri.pathSegments.last.contains('_trace')) continue;
      final Object? s = jsonDecode(e.readAsStringSync());
      if (s is Map<String, Object?>) raw[e.uri.pathSegments.last.split('.').first] = s;
    }
  }

  final List<StateRow> rows = <StateRow>[];
  for (final Object? o in st) {
    if (o is! Map<String, Object?>) continue;
    final String name = (o['state'] ?? '') as String;
    final Map<String, Object?>? s = raw[name];
    String rootId = '-';
    if (s != null && s['rootId'] is String) rootId = s['rootId']! as String;
    rows.add(StateRow(
      name,
      (o['nodes'] as num?)?.toInt() ?? 0,
      (o['images'] as num?)?.toInt() ?? 0,
      (o['tiled'] as num?)?.toInt() ?? 0,
      (o['sliced'] as num?)?.toInt() ?? 0,
      (o['filled'] as num?)?.toInt() ?? 0,
      (o['medianMs'] as num?)?.toDouble() ?? 0,
      rootId,
    ));
  }
  return rows;
}

/// 统计「真的带图 / 带文本」的节点数。
///
/// 注意口径差异（踩过一次）：`img` 字段非空的节点有 **169** 个，但其中
/// 12 个是 `plain: true` 的纯色矩形——`sprite`/`file` 全为 null，不占贴图。
/// 手抄版本写的 157 是「有 `file` 的」，那才是正确口径。
int countWith(Map<String, Object?>? s, String key) {
  if (s == null) return 0;
  final Object? ns = s['nodes'];
  if (ns is! List<Object?>) return 0;
  int n = 0;
  for (final Object? x in ns) {
    if (x is! Map<String, Object?>) continue;
    final Object? v = x[key];
    if (v is! Map<String, Object?>) continue;
    if (v.isEmpty) continue;
    if (key == 'img') {
      // 只有真的指向贴图才算「带图」；plain 纯色块不算。
      final Object? file = v['file'];
      if (file is String && file.isNotEmpty) n++;
    } else {
      n++;
    }
  }
  return n;
}

void main(List<String> args) {
  final Directory root = repoRoot();
  final bool write = args.contains('--write');
  final List<StateRow> rows = loadRows(root);

  if (rows.isEmpty) {
    stdout.writeln('FAIL gen_doc_tables build/frame_profile.json 缺失或无 states');
    exit(2);
  }

  // 状态 JSON 明细
  final Map<String, Map<String, Object?>> detail = <String, Map<String, Object?>>{};
  final Directory sd = Directory('${root.path}/app/data/states');
  for (final FileSystemEntity e in sd.listSync()) {
    if (e is! File || !e.path.endsWith('.json')) continue;
    if (e.uri.pathSegments.last.contains('_trace')) continue;
    final Object? s = jsonDecode(e.readAsStringSync());
    if (s is Map<String, Object?>) detail[e.uri.pathSegments.last.split('.').first] = s;
  }

  final String stamp = DateTime.now().toUtc().toIso8601String().substring(0, 19);

  // ① docs/STATES.md：按节点数降序，含带图/带文本
  final List<StateRow> byNodes = <StateRow>[...rows]
    ..sort((StateRow a, StateRow b) => b.nodes.compareTo(a.nodes));
  final StringBuffer statesTable = StringBuffer();
  statesTable.writeln('| 状态 | 节点 | 带图 | 带文本 | sliced | tiled | filled | rootId | 画布 |');
  statesTable.writeln('|---|---:|---:|---:|---:|---:|---:|---|---|');
  int totalNodes = 0;
  int totalImages = 0;
  for (final StateRow r in byNodes) {
    totalNodes += r.nodes;
    totalImages += r.images;
    final Map<String, Object?>? s = detail[r.state];
    final int withImg = countWith(s, 'img');
    final int withText = countWith(s, 'text');
    statesTable.writeln(
      '| `${r.state}` | ${r.nodes} | $withImg | $withText | ${r.sliced} | '
      '${r.tiled} | ${r.filled} | `${r.rootId}` | 1920×1080 |',
    );
  }
  statesTable.writeln(
    '| **合计** | **$totalNodes** | **$totalImages** | — | — | — | — | — | — |',
  );

  // ② docs/FRAME.md：按采样顺序，含耗时
  final StringBuffer frameTable = StringBuffer();
  frameTable.writeln('| 状态 | 节点 | 贴图 | tiled | sliced | 中位耗时 |');
  frameTable.writeln('|---|---:|---:|---:|---:|---:|');
  StateRow worst = rows.first;
  for (final StateRow r in rows) {
    if (r.medianMs > worst.medianMs) worst = r;
  }
  for (final StateRow r in rows) {
    final bool isWorst = r.state == worst.state;
    frameTable.writeln(
      '| ${isWorst ? '**${r.state}**' : r.state} | ${r.nodes} | ${r.images} | '
      '${r.tiled} | ${r.sliced} | ${isWorst ? '**' : ''}'
      '${r.medianMs.toStringAsFixed(2)} ms${isWorst ? '**' : ''} |',
    );
  }

  // ③ docs/12：按耗时降序
  final List<StateRow> byMs = <StateRow>[...rows]
    ..sort((StateRow a, StateRow b) => b.medianMs.compareTo(a.medianMs));
  final StringBuffer perfTable = StringBuffer();
  perfTable.writeln('| 状态 | 节点 | tiled | 中位耗时 |');
  perfTable.writeln('|---|---:|---:|---:|');
  for (final StateRow r in byMs) {
    perfTable.writeln('| `${r.state}` | ${r.nodes} | ${r.tiled} | '
        '${r.medianMs.toStringAsFixed(2)} ms |');
  }

  final Map<String, (String, String)> targets = <String, (String, String)>{
    'docs/STATES.md': ('states-table', statesTable.toString().trimRight()),
    'docs/FRAME.md': ('frame-table', frameTable.toString().trimRight()),
    'docs/12-性能表现.md': ('perf-table', perfTable.toString().trimRight()),
  };

  int written = 0;
  for (final MapEntry<String, (String, String)> e in targets.entries) {
    final File f = File('${root.path}/${e.key}');
    if (!f.existsSync()) {
      stderr.writeln('SKIP ${e.key} 不存在');
      continue;
    }
    final String src = f.readAsStringSync();
    final String begin = '<!-- BEGIN:generated ${e.value.$1} -->';
    final String end = '<!-- END:generated ${e.value.$1} -->';
    final int bi = src.indexOf(begin);
    final int ei = src.indexOf(end);
    if (bi < 0 || ei < 0 || ei < bi) {
      stderr.writeln('SKIP ${e.key} 缺标记区间 ${e.value.$1}');
      continue;
    }
    final String block = '$begin\n\n'
        '> 本表由 `tool/gen_doc_tables.dart` 从 `build/frame_profile.json` 生成。\n'
        '> 采样时间 $stamp（UTC）。节点/贴图/sliced/tiled/filled 是确定值；\n'
        '> **耗时是测量值，重跑会变**，不要拿它当固定基线。\n\n'
        '${e.value.$2}\n\n$end';
    final String next = src.substring(0, bi) + block + src.substring(ei + end.length);
    if (write) {
      f.writeAsStringSync(next);
      written++;
      stdout.writeln('WROTE ${e.key} （${e.value.$1}）');
    } else {
      stdout.writeln('--- ${e.key} ${e.value.$1} ---');
      stdout.writeln(block.split('\n').take(8).join('\n'));
    }
  }
  if (write) stdout.writeln('GENERATED files=$written states=${rows.length}');
}
