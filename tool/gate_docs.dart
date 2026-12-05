/// gate_docs —— §16.3 交付文档清单。
///
/// 手册 §16.3 列了 15 项文档，此前仓库里有 6 项**不存在**（FIDELITY / STATES /
/// UNBOUND / ORPHANS / ACCEPTANCE / LICENSING），而 `docs/01-*.md` 到
/// `docs/22-*.md` 这 22 份全部只有 3 行「（待填）」——占位符冒充交付物。
///
/// 校验：
///   1. 手册点名的 15 项全部存在且非空；
///   2. 文档内不得出现纯占位（「（待填）」「TODO」「TBD」独占一行或占满正文）；
///   3. 每份必要文档至少 20 个非空行——3 行标题 + 一句「待填」不算交付；
///   4. 双语 README 都要在。
library;

import 'dart:io';

import 'lib/gate_io.dart';

/// 手册 §16.3 清单（键 = 路径，值 = 无强制时可用 0 表示允许较短）。
const Map<String, int> _required = <String, int>{
  'README.md': 50,
  'README_EN.md': 25,
  'LICENSE': 20,
  'LICENSE-MIT': 15,
  'LICENSING.md': 30,
  'NOTICE': 20,
  'docs/FIDELITY.md': 40,
  'docs/STATES.md': 30,
  'docs/MATERIALS.md': 30,
  'docs/UNBOUND.md': 30,
  'docs/ORPHANS.md': 30,
  'docs/BLOCKED.md': 20,
  'docs/ACCEPTANCE.md': 40,
  'PROGRESS.md': 40,
  'TODO.md': 10,
  'ERRORS.md': 8,
};

const List<String> _placeholderTokens = <String>[
  '（待填）',
  '(待填)',
  '待补充',
  'TBD',
  'TODO:',
  '暂无内容',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_docs');
  final Directory root = repoRoot();
  final List<String> failures = <String>[];

  int present = 0;
  int totalLines = 0;
  for (final MapEntry<String, int> e in _required.entries) {
    final File f = File('${root.path}/${e.key}');
    if (!f.existsSync()) {
      failures.add('缺 ${e.key}');
      continue;
    }
    present++;
    final List<String> lines = f.readAsLinesSync();
    final List<String> nonEmpty =
        lines.where((String l) => l.trim().isNotEmpty).toList();
    totalLines += nonEmpty.length;
    if (nonEmpty.length < e.value) {
      failures.add('${e.key} 只有 ${nonEmpty.length} 个非空行（需 ${e.value}）');
    }
    // 占位符：命中且该行去掉占位后近乎为空 → 视作未填
    for (int i = 0; i < lines.length; i++) {
      final String t = lines[i].trim();
      if (t.isEmpty) continue;
      for (final String token in _placeholderTokens) {
        if (!t.contains(token)) continue;
        final String stripped = t
            .replaceAll(token, '')
            .replaceAll(RegExp(r'[#*\-\s:：>|]'), '');
        if (stripped.length <= 4) {
          failures.add('${e.key}:${i + 1} 是占位符「$t」');
        }
      }
    }
  }

  // 双语 README 必须对等：章节数一致，非空行数不得差出 40%。
  // 实测过英文版只有 29 行 vs 中文 55 行，且缺「目录」「门禁」两整节——
  // 双语不对等时，英文读者拿到的是删节版。
  final File zh = File('${root.path}/README.md');
  final File en = File('${root.path}/README_EN.md');
  int zhLines = 0;
  int enLines = 0;
  if (zh.existsSync() && en.existsSync()) {
    final List<String> zhL = zh.readAsLinesSync();
    final List<String> enL = en.readAsLinesSync();
    zhLines = zhL.where((String l) => l.trim().isNotEmpty).length;
    enLines = enL.where((String l) => l.trim().isNotEmpty).length;
    final int zhH2 = zhL.where((String l) => l.startsWith('## ')).length;
    final int enH2 = enL.where((String l) => l.startsWith('## ')).length;
    if (zhH2 != enH2) {
      failures.add('双语章节数不等：中文 $zhH2 个二级标题，英文 $enH2 个');
    }
    final int diff = (zhLines - enLines).abs();
    if (zhLines > 0 && diff * 100 > zhLines * 40) {
      failures.add('双语行数差 $diff（中文 $zhLines / 英文 $enLines），超出 40%');
    }
  }

  // `docs/NN-*.md` 若存在，必须是真内容而不是 3 行空壳。
  final Directory docsDir = Directory('${root.path}/docs');
  int numbered = 0;
  if (docsDir.existsSync()) {
    for (final FileSystemEntity e in docsDir.listSync()) {
      if (e is! File || !e.path.endsWith('.md')) continue;
      final String base = e.uri.pathSegments.last;
      if (!RegExp(r'^\d\d-').hasMatch(base)) continue;
      numbered++;
      final int n = e
          .readAsLinesSync()
          .where((String l) => l.trim().isNotEmpty)
          .length;
      if (n < 6) failures.add('docs/$base 只有 $n 个非空行（编号文档不许留空壳）');
    }
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'present': present,
      'required': _required.length,
      'nonEmptyLines': totalLines,
      'numberedDocs': numbered,
      'zhLines': zhLines,
      'enLines': enLines,
    },
    detail: ok
        ? '§16.3 $present/${_required.length} 项文档齐备（共 $totalLines 非空行），'
            '占位符 0 处，编号文档 $numbered 份无空壳'
        : failures.take(5).join('; '),
  );
}
