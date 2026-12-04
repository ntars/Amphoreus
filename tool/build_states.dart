/// build_states —— `app/data/states/*.json` → `assets/data/states/*.json` +
/// `lib/states/state_data.dart`（手册 T-M1-02）。
///
/// 规范化只做三件事：字段集收敛到 [Node.toJson]（丢掉 dump 里的临时键）、
/// 键顺序固定、JSON 紧凑输出。几何数值原样保留，不做任何取整——取整会直接
/// 破坏 M3 的 ≤1px 门禁。
///
///   dart run tool/build_states.dart
///   dart run tool/build_states.dart --check   # 只校验，不写盘
///   dart run tool/build_states.dart --stats   # 输出节点类型统计
///
/// 退出码：0 通过 / 1 数据不合法 / 2 环境未就绪（源目录缺失）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/models/models.dart';

const String _srcDir = 'app/data/states';
const String _outDir = 'assets/data/states';
const String _generatedPath = 'lib/states/state_data.dart';

/// 十态的节点数（手册 M1 出口标准，硬编码为对账基线，不靠脚本自证）。
const Map<String, int> _expectedCounts = <String, int>{
  'entrance': 342,
  'catalog': 457,
  'bookletCover': 410,
  'bookletPage': 410,
  'talk': 271,
  'wikiDialog': 246,
  'wikiError': 246,
  'mail': 118,
  'star': 147,
  'reward': 336,
};

void main(List<String> args) {
  final bool check = args.contains('--check');
  final bool statsOnly = args.contains('--stats');
  final Directory root = _repoRoot();
  final Directory src = Directory('${root.path}/$_srcDir');
  if (!src.existsSync()) {
    stderr.writeln('源目录不存在：$_srcDir（先跑解包）');
    exit(2);
  }

  if (statsOnly) {
    _printStateStats(src, root);
    exit(0);
  }

  final List<File> files = src
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.json') && !f.uri.pathSegments.last.startsWith('_'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  if (files.isEmpty) {
    stderr.writeln('源目录为空：$_srcDir');
    exit(2);
  }

  final List<String> ids = <String>[];
  final Map<String, int> counts = <String, int>{};
  int total = 0;
  int problems = 0;

  for (final File file in files) {
    final String state = file.uri.pathSegments.last.replaceAll('.json', '');
    late final Map<String, dynamic> json;
    try {
      json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } on FormatException catch (error) {
      stdout.writeln('FAIL $state json=${error.message}');
      problems++;
      continue;
    }

    final int schema = (json['schema'] as num?)?.toInt() ?? 0;
    final List<dynamic> rawNodes = json['nodes'] as List<dynamic>? ?? const <dynamic>[];
    if (schema != 1) {
      stdout.writeln('FAIL $state schema=$schema（预期 1）');
      problems++;
      continue;
    }
    if (rawNodes.isEmpty) {
      stdout.writeln('FAIL $state nodes=0');
      problems++;
      continue;
    }

    final List<Node> nodes = <Node>[];
    for (final dynamic raw in rawNodes) {
      if (raw is! Map<String, dynamic>) {
        stdout.writeln('FAIL $state 节点不是对象');
        problems++;
        continue;
      }
      try {
        nodes.add(Node.fromJson(raw, context: '$state/${raw['id']}'));
      } on FormatException catch (error) {
        stdout.writeln('FAIL $state ${error.message}');
        problems++;
      }
    }

    final Map<String, Node> byId = <String, Node>{for (final Node n in nodes) n.id: n};
    for (final Node node in nodes) {
      if (node.parent == null) {
        if (node.depth != 0) {
          stdout.writeln('FAIL $state ${node.id} 根节点 depth=${node.depth}');
          problems++;
        }
        continue;
      }
      final Node? parent = byId[node.parent];
      if (parent == null) {
        stdout.writeln('FAIL $state ${node.id} parent=${node.parent} 不存在');
        problems++;
      } else if (node.depth != parent.depth + 1) {
        stdout.writeln(
          'FAIL $state ${node.id} depth=${node.depth} 但父 ${parent.id} depth=${parent.depth}',
        );
        problems++;
      }
    }

    final Map<String, dynamic> normalized = <String, dynamic>{
      'schema': schema,
      'state': state,
      'canvas': json['canvas'],
      'rootId': json['rootId'],
      'nodes': <Map<String, dynamic>>[for (final Node node in nodes) node.toJson()],
    };
    final String text = jsonEncode(normalized);

    if (!check) {
      Directory('${root.path}/$_outDir').createSync(recursive: true);
      File('${root.path}/$_outDir/$state.json').writeAsStringSync(text);
    }

    final int? expected = _expectedCounts[state];
    final bool countOk = expected == null || expected == nodes.length;
    if (!countOk) problems++;
    ids.add(state);
    counts[state] = nodes.length;
    total += nodes.length;
    stdout.writeln(
      'state=$state nodes=${nodes.length}'
      '${expected == null ? '' : ' expected=$expected ${countOk ? 'PASS' : 'FAIL'}'}'
      ' bytes=${text.length}',
    );
  }

  if (!check) {
    final String generated = _generateDart(ids, counts, total);
    Directory('${root.path}/lib/states').createSync(recursive: true);
    final File generatedFile = File('${root.path}/$_generatedPath');
    final bool changed =
        !generatedFile.existsSync() || generatedFile.readAsStringSync() != generated;
    if (changed) generatedFile.writeAsStringSync(generated);
    stdout.writeln('generated=$_generatedPath changed=$changed');
  }

  final int expectedTotal = _expectedCounts.values.fold<int>(0, (int a, int b) => a + b);
  final bool totalOk = expectedTotal == total;
  if (!totalOk) problems++;
  stdout.writeln(
    'TOTAL nodes=$total expected=$expectedTotal states=${ids.length} '
    '${totalOk ? 'PASS' : 'FAIL'} problems=$problems',
  );
  exit(problems == 0 ? 0 : 1);
}

String _generateDart(List<String> ids, Map<String, int> counts, int total) {
  final StringBuffer out = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// 由 `dart run tool/build_states.dart` 生成；源是 app/data/states/*.json。')
    ..writeln('//')
    ..writeln('// 只放索引与计数，节点本体在 assets/data/states/，运行时按需加载。')
    ..writeln('library;')
    ..writeln()
    ..writeln('const int statesSchema = 1;')
    ..writeln('const int stateCount = ${ids.length};')
    ..writeln('const int stateNodeTotal = $total;')
    ..writeln()
    ..writeln('const List<String> stateIds = <String>[');
  for (final String id in ids) {
    out.writeln("  '$id',");
  }
  out
    ..writeln('];')
    ..writeln()
    ..writeln('const Map<String, int> stateNodeCounts = <String, int>{');
  for (final String id in ids) {
    out.writeln("  '$id': ${counts[id]},");
  }
  out
    ..writeln('};')
    ..writeln()
    ..writeln('const Map<String, String> stateAssetPaths = <String, String>{');
  for (final String id in ids) {
    out.writeln("  '$id': 'assets/data/states/$id.json',");
  }
  out
    ..writeln('};')
    ..writeln()
    ..writeln('String stateAssetPath(String state) {')
    ..writeln("  final String? path = stateAssetPaths[state];")
    ..writeln('  if (path == null) {')
    ..writeln("    throw ArgumentError.value(state, 'state', '未知状态');")
    ..writeln('  }')
    ..writeln('  return path;')
    ..writeln('}');
  return out.toString();
}

Directory _repoRoot() {
  Directory dir = File(Platform.script.toFilePath()).parent;
  while (true) {
    if (File('${dir.path}/pubspec.yaml').existsSync()) return dir;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) {
      stderr.writeln('找不到 pubspec.yaml');
      exit(2);
    }
    dir = parent;
  }
}

/// --stats：输出各状态的节点类型分布统计。
void _printStateStats(Directory src, Directory root) {
  final List<File> files = src
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.json') && !f.uri.pathSegments.last.startsWith('_'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  if (files.isEmpty) {
    stderr.writeln('源目录为空：$_srcDir');
    exit(2);
  }

  final Map<String, Map<String, int>> typeCounts = <String, Map<String, int>>{};
  int grandTotal = 0;

  for (final File file in files) {
    final String state = file.uri.pathSegments.last.replaceAll('.json', '');
    late final Map<String, dynamic> json;
    try {
      json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } on FormatException {
      continue;
    }

    final List<dynamic> rawNodes = json['nodes'] as List<dynamic>? ?? const <dynamic>[];
    final Map<String, int> counts = <String, int>{};

    for (final dynamic raw in rawNodes) {
      if (raw is! Map<String, dynamic>) continue;
      final String? cls = raw['cls'] as String?;
      if (cls == null) continue;
      counts[cls] = (counts[cls] ?? 0) + 1;
    }

    typeCounts[state] = counts;
    grandTotal += counts.values.fold<int>(0, (int a, int b) => a + b);
  }

  // 输出表格：状态 | 总节点 | 各类型计数
  final List<String> states = typeCounts.keys.toList()..sort();
  // 收集所有类型名
  final Set<String> allTypes = <String>{};
  for (final Map<String, int> counts in typeCounts.values) {
    allTypes.addAll(counts.keys);
  }
  final List<String> sortedTypes = allTypes.toList()..sort();

  // 表头
  final StringBuffer header = StringBuffer('state');
  for (final String type in sortedTypes) {
    header.write('\t$type');
  }
  header.writeln('\ttotal');

  // 数据行
  final StringBuffer body = StringBuffer();
  for (final String state in states) {
    final Map<String, int> counts = typeCounts[state]!;
    body.write(state);
    int stateTotal = 0;
    for (final String type in sortedTypes) {
      final int count = counts[type] ?? 0;
      stateTotal += count;
      body.write('\t$count');
    }
    body.writeln('\t$stateTotal');
  }

  stdout.writeln(header.toString());
  stdout.writeln(body.toString());
  stdout.writeln('GRAND_TOTAL=$grandTotal');
}
