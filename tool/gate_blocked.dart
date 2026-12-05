/// gate_blocked —— R-AMP-15（数据不足写 BLOCKED + 缺什么，不许编造）。
///
/// 手册 §5.6 的机器判定写作「输出格式校验」，但仓库里**没有** `docs/BLOCKED.md`，
/// 也没有任何校验它的脚本——卡住时写一段自我分析而不是三列词表，没人拦。
///
/// 现校验：
///   1. `docs/BLOCKED.md` 存在；
///   2. 表头严格为「事项 / 缺什么 / 已排除的假设 / 谁来决」四列；
///   3. 每条记录四列都非空（`待定`/`未知` 不算「缺什么」）；
///   4. 手册 §16.3 点名的四项必须登记：wikiDialog、DevUI_Page、
///      `bookletPage → wikiDialog`、`click:term` / `click:mimi`；
///   5. 每条「谁来决」必须是「人」开头——模型自己裁决不算 BLOCKED。
library;

import 'dart:io';

import 'lib/gate_io.dart';

const List<String> _columns = <String>[
  '事项',
  '缺什么',
  '已排除的假设',
  '谁来决',
];

const List<String> _requiredTopics = <String>[
  'wikiDialog',
  'DevUI_Page',
  'bookletPage',
  'click:term',
  'click:mimi',
];

/// 材质线的两个硬阻塞必须一直登记着。
///
/// 原因：这两条都被「以为已经解决」过——
///   · 「34 材质有 B/C 等级」曾让人以为材质系统在工作，实际零消费者；
///   · 「`m_Material` 没读」曾被当成导出脚本偷懒，实际缺 IL2CPP 元数据。
/// 一旦从台账消失，下一个人会再花一整轮去重试同样的死路。
const List<String> _requiredMaterialBlockers = <String>[
  'm_Material',
  'global-metadata',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_blocked');
  final Directory root = repoRoot();
  final File file = File('${root.path}/docs/BLOCKED.md');
  if (!file.existsSync()) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'rows': 0},
      detail: 'R-AMP-15 docs/BLOCKED.md 不存在（卡住时必须落成四列词表）',
    );
  }
  final List<String> lines = file.readAsLinesSync();
  final List<String> failures = <String>[];

  // 表头
  int headerAt = -1;
  for (int i = 0; i < lines.length; i++) {
    final String l = lines[i].trim();
    if (l.startsWith('|') && _columns.every((String c) => l.contains(c))) {
      headerAt = i;
      break;
    }
  }
  if (headerAt < 0) {
    failures.add('缺四列表头「事项 / 缺什么 / 已排除的假设 / 谁来决」');
  }

  int rows = 0;
  final String whole = file.readAsStringSync();
  if (headerAt >= 0) {
    for (int i = headerAt + 2; i < lines.length; i++) {
      final String l = lines[i].trim();
      if (!l.startsWith('|')) {
        if (rows > 0) break; // 表格结束
        continue;
      }
      final List<String> cells = l
          .split('|')
          .map((String c) => c.trim())
          .where((String c) => c.isNotEmpty)
          .toList();
      rows++;
      if (cells.length != 4) {
        failures.add('第 ${i + 1} 行有 ${cells.length} 列（应为 4）');
        continue;
      }
      for (int c = 0; c < 4; c++) {
        if (cells[c].isEmpty ||
            cells[c] == '—' ||
            cells[c] == '待定' ||
            cells[c] == '未知') {
          failures.add('第 ${i + 1} 行「${_columns[c]}」为空/占位');
        }
      }
      if (!cells[3].startsWith('人')) {
        failures.add('第 ${i + 1} 行「谁来决」未以「人」开头');
      }
    }
  }

  for (final String topic in _requiredTopics) {
    if (!whole.contains(topic)) {
      failures.add('手册点名的 BLOCKED 项未登记：$topic');
    }
  }
  for (final String topic in _requiredMaterialBlockers) {
    if (!whole.contains(topic)) {
      failures.add('材质线的硬阻塞未登记：$topic（缺 IL2CPP 元数据导致 '
          'Image.m_Material 不可读，别当成导出脚本偷懒）');
    }
  }
  if (rows < 5) failures.add('BLOCKED 记录只有 $rows 条（< 5）');

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'rows': rows,
      'topics': _requiredTopics.length,
      'materialBlockers': _requiredMaterialBlockers.length,
      'columns': _columns.length,
    },
    detail: ok
        ? 'R-AMP-15 $rows 条 BLOCKED 记录四列齐备，'
            '${_requiredTopics.length} 个手册点名项 + '
            '${_requiredMaterialBlockers.length} 个材质硬阻塞已登记'
        : failures.take(4).join('; '),
  );
}
