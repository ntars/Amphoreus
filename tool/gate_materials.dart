/// gate_materials —— 判据 6 / T-M1-05 材质分级机器判定（手册 §6.8）。
///
/// 旧 `gate_coverage` 只数了 materialNum=34，不验等级字段——34 个材质此前
/// 没有任何 grade / difference 字段，判据 6 等于没实现。本门禁要求：
///   1. 材质数 = 34；
///   2. 每个 grade ∈ {A, B, C}；
///   3. 每个 difference / parameterSource 非空且不是「已实现」敷衍；
///   4. docs/MATERIALS.md 存在且逐材质表行数 = 34。
///
/// **第五项校验（2026-12-05 加）：等级必须有真实消费者。**
///
/// 起因：34 个材质被标成 26 个 B + 8 个 C，差异说明写着「伪元素 RGB 分离」
/// 「background-position 近似 UV 平移」「未用 WebGL」——**全都不属于这个项目**。
/// 这是 Flutter Canvas 项目，没有 DOM、没有 CSS、没有伪元素。
///
/// 查下来：`lib/` 里**没有任何代码读 `materials.json`**，十态节点里
/// `img.material` **引用数为 0**。也就是说材质系统整体是「数据已提取、
/// 链路未接通」，而这些 B/C 等级是**给不存在的实现发的奖**。
///
/// 现在要求：grade ∈ {A, B, C} 时，必须满足以下任一条件，否则判红：
///   · 十态节点里存在 `img.material == 该材质名` 的引用；
///   · `lib/` 里有代码读取 `materials.json`。
///
/// 两条都不成立 → 只能标 `N`（未实现：参数已提取，渲染未接通）。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// 收集十态节点里被引用的材质名。
Set<String> _referencedMaterials(Directory root) {
  final Set<String> out = <String>{};
  final Directory sd = Directory('${root.path}/app/data/states');
  if (!sd.existsSync()) return out;
  void walk(Object? node) {
    if (node is Map<String, Object?>) {
      final Object? img = node['img'];
      if (img is Map<String, Object?>) {
        final Object? m = img['material'];
        if (m is String && m.isNotEmpty) out.add(m);
      }
      for (final Object? v in node.values) {
        if (v is List<Object?>) v.forEach(walk);
      }
    } else if (node is List<Object?>) {
      node.forEach(walk);
    }
  }

  for (final FileSystemEntity e in sd.listSync()) {
    if (e is! File || !e.path.endsWith('.json')) continue;
    if (e.uri.pathSegments.last.contains('_trace')) continue;
    try {
      walk(jsonDecode(e.readAsStringSync()));
    } on FormatException {
      continue;
    }
  }
  return out;
}

/// `lib/` 里是否有代码读 `materials.json`。
List<String> _libConsumers(Directory root) {
  final List<String> hits = <String>[];
  final Directory lib = Directory('${root.path}/lib');
  if (!lib.existsSync()) return hits;
  for (final FileSystemEntity e in lib.listSync(recursive: true)) {
    if (e is! File || !e.path.endsWith('.dart')) continue;
    final String src = e.readAsStringSync();
    if (src.contains('materials.json') || src.contains('materials/')) {
      hits.add(e.path.substring(root.path.length + 1));
    }
  }
  return hits;
}

/// 从 `lib/render/material.dart` 读 `implementedKinds` 集合。
///
/// 这是**唯一的等级许可来源**：一个 kind 只有登记在那里，它的材质才配谈
/// A/B/C。这样「等级」始终绑定到真实代码，而不是绑定到一张手工维护的表。
///
/// 解析方式：取 `const Set<String> implementedKinds = <String>{ ... };`
/// 之间的单引号字符串。不做全 Dart 解析——这里只要求集合字面量保持简单，
/// 变复杂了就该换解析器，而不是放宽校验。
Set<String> _implementedKinds(Directory root) {
  final File f = File('${root.path}/lib/render/material.dart');
  if (!f.existsSync()) return <String>{};
  final String src = f.readAsStringSync();
  final int i = src.indexOf('implementedKinds');
  if (i < 0) return <String>{};
  final int open = src.indexOf('<String>{', i);
  if (open < 0) return <String>{};
  final int close = src.indexOf('};', open);
  if (close < 0) return <String>{};
  final String body = src.substring(open + '<String>{'.length, close);
  return RegExp(r"'([A-Za-z0-9_]+)'")
      .allMatches(body)
      .map((RegExpMatch m) => m.group(1)!)
      .toSet();
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_materials');
  final Directory root = repoRoot();
  final List<dynamic>? materials = readJsonList(root, 'app/data/materials.json');
  if (materials == null) {
    cli.environmentError('缺少 app/data/materials.json');
  }

  final Set<String> referenced = _referencedMaterials(root);
  final List<String> consumers = _libConsumers(root);
  final Set<String> implemented = _implementedKinds(root);
  // 全局兜底：既没节点引用、也没 lib 消费者时，任何材质都不配等级。
  final bool hasAnyConsumer = referenced.isNotEmpty || consumers.isNotEmpty;

  final List<String> failed = <String>[];
  for (final dynamic entry in materials) {
    if (entry is! Map<String, dynamic>) {
      failed.add('non-map');
      continue;
    }
    final String name = (entry['name'] as String?) ?? '?';
    final String grade = (entry['grade'] as String?) ?? '';
    final String difference = (entry['difference'] as String?) ?? '';
    final String source = (entry['parameterSource'] as String?) ?? '';
    if (!<String>{'A', 'B', 'C', 'N'}.contains(grade)) failed.add('$name:grade=$grade');
    // 没有真实消费者时，不许发 A/B/C——那是给不存在的实现发等级。
    final String kind = (entry['kind'] as String?) ?? 'Other';
    final bool kindImplemented = implemented.contains(kind);
    final bool stockReferenced = referenced.contains(name);
    // 该材质是否「有资格谈等级」：
    //   ① 被节点实际引用（最硬的证据），或
    //   ② 其 kind 已登记在 lib 的 implementedKinds 里（有真实现可求值）
    final bool eligible = stockReferenced || (hasAnyConsumer && kindImplemented);
    if (!hasAnyConsumer && grade != 'N') {
      failed.add('$name:grade=$grade 但材质零消费者（节点引用 ${referenced.length}，'
          'lib 读取 ${consumers.length}）→ 只能标 N');
    } else if (!eligible && grade != 'N') {
      failed.add('$name:grade=$grade 但 kind=$kind 未在 lib/render/material.dart '
          '的 implementedKinds 登记，也无节点引用 → 只能标 N');
    }
    // A 级要求「观感逐像素一致」。没有节点引用就没有可对比的渲染结果，
    // 也就无从谈一致——所以 A 级必须同时满足「kind 已实现」与「节点引用」。
    if (grade == 'A' && !stockReferenced) {
      failed.add('$name:grade=A 但节点从未引用该材质，'
          '没有可对比的渲染结果，不能称观感一致 → 最高 B');
    }
    if (grade == 'A' && !kindImplemented) {
      failed.add('$name:grade=A 但 kind=$kind 未实现求值 → 最高 C');
    }
    if (eligible && grade == 'N') {
      failed.add('$name:grade=N 但已具备等级资格'
          '（节点引用=${stockReferenced ? "是" : "否"}，'
          'kind 已实现=${kindImplemented ? "是" : "否"}）→ 应重新评级');
    }
    if (difference.isEmpty || difference == '已实现') {
      failed.add('$name:difference-empty');
    }
    if (source.isEmpty) failed.add('$name:source-empty');
  }

  final int bCount = materials.where((dynamic e) =>
      e is Map<String, dynamic> && e['grade'] == 'B').length;

  final File doc = File('${root.path}/docs/MATERIALS.md');
  int docRows = 0;
  if (doc.existsSync()) {
    for (final String line in doc.readAsStringSync().split('\n')) {
      if (line.startsWith('| `') && line.contains(' | **')) docRows++;
    }
  } else {
    failed.add('docs/MATERIALS.md 缺失');
  }

  final int abcCount = materials.where((dynamic e) =>
      e is Map<String, dynamic> &&
      <String>{'A', 'B', 'C'}.contains(e['grade'])).length;
  final int nCount = materials.where((dynamic e) =>
      e is Map<String, dynamic> && e['grade'] == 'N').length;
  // 文档里的等级汇总必须与 materials.json 实际分布一致。
  // 生成器曾把「34 个材质全部 N 级」写死，改完等级后文档还在说全 N——
  // 生成式文档一旦有硬编码段落，就退化成了手抄。
  if (doc.existsSync()) {
    final String docText = doc.readAsStringSync();
    final RegExpMatch? m = RegExp(
      r'(\d+) 个 B 级 \+ (\d+) 个 N 级，A 级 (\d+) 个',
    ).firstMatch(docText);
    if (m == null) {
      failed.add('docs/MATERIALS.md 缺「N 个 B 级 + N 个 N 级，A 级 N 个」汇总行');
    } else {
      final int docB = int.parse(m.group(1)!);
      final int docN = int.parse(m.group(2)!);
      final int docA = int.parse(m.group(3)!);
      final int realA = materials.where((dynamic e) =>
          e is Map<String, dynamic> && e['grade'] == 'A').length;
      if (docB != bCount || docN != nCount || docA != realA) {
        failed.add('文档汇总与数据不符：文档 B$docB/N$docN/A$docA，'
            '实际 B$bCount/N$nCount/A$realA');
      }
    }
  }

  final bool shapeOk = materials.length == 34 && docRows == 34;
  cli.report(
    ok: failed.isEmpty && shapeOk,
    metrics: <String, Object?>{
      'materials': materials.length,
      'gradedABC': abcCount,
      'gradedN': nCount,
      'nodeRefs': referenced.length,
      'libConsumers': consumers.length,
      'implementedKinds': implemented.length,
      'docRows': docRows,
      'failed': failed.length,
    },
    detail: failed.isEmpty && shapeOk
        ? '判据 6：'
            '${materials.length} 材质逐一等级 + 差异说明 + 文档；'
            'A/B/C $abcCount 个、N（未接通）$nCount 个；'
            '节点引用 ${referenced.length}、lib 读取 ${consumers.length}、已实现 kind ${implemented.length} 种'
        : '失败=${failed.take(4).join(',')}',
  );
}
