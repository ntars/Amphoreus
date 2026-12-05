/// gate_todo —— 手册 §0A.7 TODO 约定。
///
/// 原文三条硬约定：
///   1. 格式固定三列 `[ ] 事项 | 阻塞原因 | 谁来决`；
///   2. **模型不许往里写「已完成」**——完成证据写 `PROGRESS.md` 的 evidence 段；
///   3. 第三列是「谁来决」，不是状态。
///
/// 此前 `TODO.md` 三条全违反：第一列没有 `[ ]` 前缀；29 行里混了 5 行标「完成」；
/// 第三列出现 `完成` / `已决策` / `已决策-不修` / `缺源` / `需要` 五种状态词。
/// 「完成」混在待决清单里，待决清单就不再是待决清单。
///
/// 校验：
///   · 表格每行恰好三个非空单元格；
///   · 待决表（`## 人决` / `## 模型决` 段内）第一列必须以 `[ ]` 开头；
///   · 第三列只能是 `人` 或 `模型`；
///   · 待决段内不得出现状态词（完成/已决策/已修/已实现）；
///   · 至少各有 1 条人决与模型决（空表等于没清单）。
library;

import 'dart:io';

import 'lib/gate_io.dart';

const Set<String> _allowedDeciders = <String>{'人', '模型'};

const List<String> _statusWords = <String>[
  '完成',
  '已决策',
  '已修',
  '已实现',
  '已解决',
  '需要',
  '缺源',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_todo');
  final Directory root = repoRoot();
  final File file = File('${root.path}/TODO.md');
  if (!file.existsSync()) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'rows': 0},
      detail: '§0A.7 TODO.md 不存在',
    );
  }
  final List<String> lines = file.readAsLinesSync();
  final List<String> failures = <String>[];

  int humanRows = 0;
  int modelRows = 0;
  int openRows = 0;
  String section = '';
  bool inTodoTable = false;

  for (int i = 0; i < lines.length; i++) {
    final String raw = lines[i];
    final String t = raw.trim();

    if (t.startsWith('## ')) {
      section = t.substring(3).trim();
      inTodoTable = section.contains('人决') || section.contains('模型决');
      continue;
    }
    if (!t.startsWith('|')) {
      if (inTodoTable && !t.startsWith('|---') && t.isNotEmpty) {
        // 表格被非表格行打断，视为段落结束
      }
      continue;
    }
    if (t.replaceAll('|', '').replaceAll('-', '').replaceAll(':', '').trim().isEmpty) {
      continue; // 分隔行
    }
    final List<String> cells = t
        .split('|')
        .map((String c) => c.trim())
        .where((String c) => c.isNotEmpty)
        .toList();
    // 表头行
    if (cells.isNotEmpty && cells.first.contains('事项')) continue;

    if (!inTodoTable) continue;
    openRows++;

    if (cells.length != 3) {
      failures.add('第 ${i + 1} 行有 ${cells.length} 列（应为 3）');
      continue;
    }
    if (!cells[0].startsWith('[ ]')) {
      failures.add('第 ${i + 1} 行缺 `[ ]` 前缀：${cells[0]}');
    }
    for (final String w in _statusWords) {
      if (cells[2].contains(w) || cells[0].contains(w)) {
        failures.add('第 ${i + 1} 行待决表出现状态词「$w」');
      }
    }
    if (!_allowedDeciders.contains(cells[2])) {
      failures.add('第 ${i + 1} 行「谁来决」为「${cells[2]}」，只允许 人/模型');
      continue;
    }
    if (cells[2] == '人') {
      humanRows++;
    } else {
      modelRows++;
    }
    if (cells[1].trim().isEmpty) {
      failures.add('第 ${i + 1} 行「阻塞原因」为空');
    }
  }

  if (humanRows < 1) failures.add('「人决」段没有待决项');
  if (modelRows < 1) failures.add('「模型决」段没有待决项');

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'openRows': openRows,
      'human': humanRows,
      'model': modelRows,
    },
    detail: ok
        ? '§0A.7 TODO.md $openRows 条待决（人决 $humanRows / 模型决 $modelRows），'
            '全部 `[ ]` 前缀、三列齐备、第三列只含 人/模型'
        : failures.take(5).join('; '),
  );
}
