/// gate_canon —— R-AMP-22（世界模拟每条规则必须有出处）。
///
/// 手册 0A.1 的机器判定是「`canon.py` 的 `source` 字段非空」，但本项目的
/// canon 数据在 `lib/sim/canon.dart`，**没有 canon.py**——这条规则一直没有
/// 任何机器判定，出处全靠注释口头约定。
///
/// 现固化三条：
///   1. 每个顶层 `canon*` 数据集合都必须有 `// source: <档位>: <依据>`，
///      档位只能是 `canon` / `wiki` / `design` 三档之一；
///   2. 出处注册表 `canonSources` 至少 8 条，每条有 `title` 与 `url`；
///   3. 只要出现 `design` 档，界面（`app/data/about.json` 的 facts）就必须
///      明示「本作设计/本作设定」，不许把 design 冒充官方数据。
///
/// 派生的 `*ById` / `*BySpark` 等索引不算数据集合，不要求出处。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// 派生索引的前缀/后缀，不要求 source。
bool _isDerived(String name) =>
    name.endsWith('ById') ||
    name.endsWith('BySpark') ||
    name.endsWith('BySignal') ||
    name.endsWith('ByCity') ||
    name.endsWith('ByIdx') ||
    name.startsWith('titanOf') ||
    name.startsWith('citiesOf') ||
    name.startsWith('scionsOf');

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_canon');
  final Directory root = repoRoot();
  final File canon = File('${root.path}/lib/sim/canon.dart');
  if (!canon.existsSync()) {
    cli.environmentError('缺少 lib/sim/canon.dart');
  }
  final List<String> lines = canon.readAsLinesSync();

  final List<String> failures = <String>[];
  final Map<String, String> declared = <String, String>{};
  int derived = 0;

  final RegExp decl = RegExp(r'^const\s+(?:Map|List)<[^=]*>\s+(\w+)\s*=');
  for (int i = 0; i < lines.length; i++) {
    final RegExpMatch? m = decl.firstMatch(lines[i]);
    if (m == null) continue;
    final String name = m.group(1)!;
    if (_isDerived(name)) {
      derived++;
      continue;
    }
    // 声明前 6 行内找 `// source: <tier>: ...`
    String? tier;
    for (int back = 1; back <= 6 && i - back >= 0; back++) {
      final String prev = lines[i - back].trim();
      final RegExpMatch? sm =
          RegExp(r'^//\s*source:\s*(canon|wiki|design)\s*[:：]').firstMatch(prev);
      if (sm != null) {
        tier = sm.group(1);
        break;
      }
      if (prev.startsWith('const ')) break; // 越过上一个声明就停
    }
    if (tier == null) {
      failures.add('$name 缺 // source: <canon|wiki|design>: <依据>');
    } else {
      declared[name] = tier;
    }
  }

  if (declared.isEmpty) {
    failures.add('未解析到任何 canon 数据集合');
  }

  // 注册表条目数：canonSources 里每条应有 title 与 url。
  final int titleCount =
      RegExp(r"'title'\s*:").allMatches(canon.readAsStringSync()).length;
  final int urlCount = RegExp(r"'url'\s*:").allMatches(canon.readAsStringSync()).length;
  if (titleCount < 8) failures.add('canonSources title 条目 $titleCount < 8');
  if (urlCount < 8) failures.add('canonSources url 条目 $urlCount < 8');

  // design 档必须界面明示。
  //
  // 旧实现只做 `about.readAsStringSync().contains('本作设计')`——**整份文件任意
  // 位置出现这五个字就算过**。破坏测试：把 `designNote` 整个删掉、另加一个
  // 无关字段 `{"unrelatedField": "本作设计"}`，门禁照样 PASS（uiLabeled=true）。
  // 它证明的是「文件里有个词」，不是「界面上有标注」。
  //
  // 现在查三件事，缺一不可：
  //   1. `about.json` 有 **结构化字段** `designNote`，非空；
  //   2. 该字段值本身就含「本作设计」/「本作设定」（不是别处的散字）；
  //   3. `lib/` 里确实有代码读它并渲染到界面上——没有消费者等于没标注。
  final int designCount =
      declared.values.where((String t) => t == 'design').length;
  bool uiLabeled = false;
  String designProblem = '';
  final File about = File('${root.path}/app/data/about.json');
  if (!about.existsSync()) {
    designProblem = '缺少 app/data/about.json';
  } else {
    final Object? doc = jsonDecode(about.readAsStringSync());
    final Object? note =
        doc is Map<String, Object?> ? doc['designNote'] : null;
    final String noteText = note is String ? note.trim() : '';
    if (noteText.isEmpty) {
      designProblem = 'about.json 缺 `designNote` 字段或为空——'
          'design 档没有可渲染的标注文本';
    } else if (!noteText.contains('本作设计') && !noteText.contains('本作设定')) {
      designProblem = '`designNote` 值里没有「本作设计」/「本作设定」：'
          '「$noteText」';
    } else {
      // 有字段有文字，还得有人把它画出来。
      final Directory libDir = Directory('${root.path}/lib');
      bool hasConsumer = false;
      if (libDir.existsSync()) {
        for (final FileSystemEntity e in libDir.listSync(recursive: true)) {
          if (e is! File || !e.path.endsWith('.dart')) continue;
          final String body = e.readAsStringSync();
          if (body.contains("'designNote'") && body.contains('designNote')) {
            hasConsumer = true;
            break;
          }
        }
      }
      if (!hasConsumer) {
        designProblem = 'lib/ 里没有任何代码读 `designNote`：'
            '字段存在但界面不会显示（沉默一致性）';
      } else {
        uiLabeled = true;
      }
    }
  }
  if (designCount > 0 && !uiLabeled) {
    failures.add('存在 $designCount 个 design 档集合，但界面未明示：$designProblem');
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'collections': declared.length,
      'derived': derived,
      'canon': declared.values.where((String t) => t == 'canon').length,
      'wiki': declared.values.where((String t) => t == 'wiki').length,
      'design': designCount,
      'sources': titleCount,
      'uiLabeled': uiLabeled,
    },
    detail: ok
        ? 'R-AMP-22 ${declared.length} 个 canon 集合全部有档位出处'
            '（canon ${declared.values.where((String t) => t == 'canon').length}'
            ' / wiki ${declared.values.where((String t) => t == 'wiki').length}'
            ' / design $designCount），注册表 $titleCount 条，design 已界面明示'
        : failures.take(4).join('; '),
  );
}
