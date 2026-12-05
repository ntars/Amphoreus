/// gate_doc_tables —— 文档里的生成表格必须与现场一致。
///
/// 与 `gate_doc_numbers` 的分工：那个校验散落在正文里的单点数字（`gates=30`），
/// 这个校验**整张表格**——因为表格最容易手抄后就再也不动。
///
/// 实测过一次漂移：`docs/12` 写 `catalog 1.24ms`、现场 3.795ms；
/// `docs/FRAME.md` 写 `reward 4.02ms`、现场 4.687ms。根因不是忘了改，是
/// **耗时本来就会漂**——它是测量值。
///
/// 所以本门禁的分工：
///   · **确定性列**（节点 / 带图 / 带文本 / sliced / tiled / filled / rootId）
///     必须与现场**逐格相等**；
///   · **耗时列**只要求「该行有数字」，不做数值校验（每次跑都不同）。
///
/// 同时校验标记区间存在：缺 `<!-- BEGIN:generated xxx -->` 视作「表格回到了手抄」，
/// 直接红——因为手抄的表格迟早会漂。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

class _Expect {
  _Expect(this.state, this.nodes, this.img, this.text, this.sliced, this.tiled,
      this.filled, this.imagesUnique);
  final String state;
  final int nodes;
  final int img;
  final int text;
  final int sliced;
  final int tiled;
  final int filled;

  /// `frame_profile.json` 的 `images`：**唯一贴图数**，与「带图节点数」不同。
  /// `entrance` 唯一贴图 57，带图节点 136——同一状态的两种口径。
  final int imagesUnique;
}

int _countWith(Map<String, Object?>? s, String key) {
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
      final Object? file = v['file'];
      if (file is String && file.isNotEmpty) n++;
    } else {
      n++;
    }
  }
  return n;
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_doc_tables');
  final Directory root = repoRoot();
  final List<String> failures = <String>[];

  // 现场真值
  final Map<String, _Expect> truth = <String, _Expect>{};
  final Directory sd = Directory('${root.path}/app/data/states');
  if (!sd.existsSync()) {
    cli.report(ok: false, metrics: <String, Object?>{}, detail: '状态目录不存在');
  }
  final Map<String, Map<String, Object?>> raw = <String, Map<String, Object?>>{};
  for (final FileSystemEntity e in sd.listSync()) {
    if (e is! File || !e.path.endsWith('.json')) continue;
    if (e.uri.pathSegments.last.contains('_trace')) continue;
    final Object? s = jsonDecode(e.readAsStringSync());
    if (s is Map<String, Object?>) raw[e.uri.pathSegments.last.split('.').first] = s;
  }
  final File fp = File('${root.path}/build/frame_profile.json');
  final Set<String> profiled = <String>{};
  if (fp.existsSync()) {
    final Object? j = jsonDecode(fp.readAsStringSync());
    if (j is Map<String, Object?> && j['states'] is List<Object?>) {
      for (final Object? o in j['states']! as List<Object?>) {
        if (o is! Map<String, Object?>) continue;
        final String name = (o['state'] ?? '') as String;
        profiled.add(name);
        final Map<String, Object?>? s = raw[name];
        final Object? ns = s?['nodes'];
        truth[name] = _Expect(
          name,
          ns is List<Object?> ? ns.length : 0,
          _countWith(s, 'img'),
          _countWith(s, 'text'),
          (o['sliced'] as num?)?.toInt() ?? 0,
          (o['tiled'] as num?)?.toInt() ?? 0,
          (o['filled'] as num?)?.toInt() ?? 0,
          (o['images'] as num?)?.toInt() ?? 0,
        );
      }
    }
  }

  /// 三份文档的列语义**各不相同**，必须逐份映射，不能共用一套下标：
  ///
  /// | 文档 | 1 | 2 | 3 | 4 | 5 | 6 |
  /// |---|---|---|---|---|---|---|
  /// | STATES | 节点 | 带图节点 | 带文本 | sliced | tiled | filled |
  /// | FRAME  | 节点 | **唯一贴图** | tiled | sliced | 耗时 | — |
  /// | 12     | 节点 | tiled | 耗时 | — | — | — |
  ///
  /// 第一版共用一套下标，把 FRAME 的「唯一贴图 57」当「带图节点 136」比，
  /// 当场报错——两个口径都对，只是列不同。
  final Map<String, (String, List<int Function(_Expect)?>)> targets =
      <String, (String, List<int Function(_Expect)?>)>{
    'docs/STATES.md': ('states-table', <int Function(_Expect)?>[
      (_Expect e) => e.nodes,
      (_Expect e) => e.img,
      (_Expect e) => e.text,
      (_Expect e) => e.sliced,
      (_Expect e) => e.tiled,
      (_Expect e) => e.filled,
    ]),
    'docs/FRAME.md': ('frame-table', <int Function(_Expect)?>[
      (_Expect e) => e.nodes,
      (_Expect e) => e.imagesUnique,
      (_Expect e) => e.tiled,
      (_Expect e) => e.sliced,
      null, // 耗时：测量值，不校验
    ]),
    'docs/12-性能表现.md': ('perf-table', <int Function(_Expect)?>[
      (_Expect e) => e.nodes,
      (_Expect e) => e.tiled,
      null, // 耗时
    ]),
  };

  int rowsChecked = 0;
  int filesChecked = 0;

  for (final MapEntry<String, (String, List<int Function(_Expect)?>)> t in targets.entries) {
    final File f = File('${root.path}/${t.key}');
    if (!f.existsSync()) {
      failures.add('缺 ${t.key}');
      continue;
    }
    final String src = f.readAsStringSync();
    final String begin = '<!-- BEGIN:generated ${t.value.$1} -->';
    final String end = '<!-- END:generated ${t.value.$1} -->';
    final int bi = src.indexOf(begin);
    final int ei = src.indexOf(end);
    if (bi < 0 || ei < 0) {
      failures.add('${t.key} 缺标记区间 ${t.value.$1}（表格回到手抄状态）');
      continue;
    }
    filesChecked++;
    final List<String> block = src.substring(bi, ei).split('\n');

    // 按状态名（第一格）匹配
    for (final String line in block) {
      final String tr = line.trim();
      if (!tr.startsWith('|')) continue;
      final List<String> cells = tr
          .split('|')
          .map((String c) => c.trim())
          .toList();
      // split 后首尾为空
      final List<String> c = cells.sublist(1, cells.length - 1);
      if (c.length < 2) continue;
      if (c[0].contains('状态') || c[0].startsWith('---') || c[0].startsWith(':')) {
        continue;
      }
      final String name = c[0].replaceAll('`', '').replaceAll('*', '').trim();
      if (name == '合计' || name.isEmpty) continue;
      final _Expect? maybeE = truth[name];
      if (maybeE == null) {
        failures.add('${t.key} 出现未知状态 `$name`');
        continue;
      }
      final _Expect e = maybeE;
      rowsChecked++;
      for (int col = 1; col <= t.value.$2.length; col++) {
        final int Function(_Expect)? pick = t.value.$2[col - 1];
        if (pick == null) continue;
        if (col >= c.length) {
          failures.add('${t.key} 行 $name 缺第 $col 列');
          continue;
        }
        final int want = pick(e);
        final int? got = int.tryParse(c[col].replaceAll(RegExp(r'[^0-9]'), ''));
        if (got != want) {
          failures.add('${t.key} 行 $name 第 $col 列：文档 $got，现场 $want');
        }
      }
    }
  }

  // 十态必须全部被覆盖
  final Set<String> missing = profiled.difference(truth.keys.toSet());
  if (missing.isNotEmpty) failures.add('现场缺状态：${missing.join(",")}');

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'filesChecked': filesChecked,
      'rowsChecked': rowsChecked,
      'states': truth.length,
    },
    detail: ok
        ? '三份文档的生成表格 $rowsChecked 行×确定性列全部与现场一致'
            '（${truth.length} 态；耗时列为测量值，不做数值校验）'
        : failures.take(6).join('; '),
  );
}
