/// gate_errors —— 手册 §0A.3 返工三元组。
///
/// 原文：「每次返工写入三元组『规则 ID → 根因 → 正确做法』到 `ERRORS.md`，
/// 下一轮随入口包注入。这是质量门禁。」
///
/// 此前 `ERRORS.md` 只有 4 条，而实际发生的返工远超这个数——测量方法错、
/// 扫错目录、口径猜测、台账长期红、文档谎报、工具假设不存在……全散在
/// `STATUS.md` 里，而 `ERRORS.md` 才是「下一轮会注入」的那份。没写进去的，
/// 下轮还会再犯。
///
/// 校验：
///   1. 每个 `##` 条目标题必须同时含 `→ 根因：` 与 `→ 正确做法：`；
///   2. 每条正文必须有「现象」与「修复」两行；
///   3. 条目数 ≥ 10（少于此说明返工没记账）；
///   4. 标题必须带可识别的规则 ID：`R-AMP-XX` / `§x.x` / `0A.x` / 手册卡号。
library;

import 'dart:io';

import 'lib/gate_io.dart';

final RegExp _ruleId = RegExp(
  r'(R-AMP-\d+|\d+A\.\d+|§\d+(\.\d+)?|T-M\d-\d+)',
);

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_errors');
  final Directory root = repoRoot();
  final File file = File('${root.path}/ERRORS.md');
  if (!file.existsSync()) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'entries': 0},
      detail: '§0A.3 ERRORS.md 不存在',
    );
  }

  final List<String> lines = file.readAsLinesSync();
  final List<String> failures = <String>[];

  int entries = 0;
  int withRuleId = 0;
  int i = 0;
  while (i < lines.length) {
    final String t = lines[i].trim();
    if (!t.startsWith('## ')) {
      i++;
      continue;
    }
    entries++;
    final String heading = t.substring(3).trim();
    // 收集条目正文（到下一个 ## 或 --- 为止）
    final List<String> body = <String>[];
    int j = i + 1;
    while (j < lines.length) {
      final String b = lines[j].trim();
      if (b.startsWith('## ') || b == '---') break;
      if (b.isNotEmpty) body.add(b);
      j++;
    }
    if (!heading.contains('→ 根因：')) {
      failures.add('第 ${i + 1} 行条目缺「→ 根因：」');
    }
    if (!heading.contains('→ 正确做法：')) {
      failures.add('第 ${i + 1} 行条目缺「→ 正确做法：」');
    }
    if (_ruleId.hasMatch(heading)) {
      withRuleId++;
    } else {
      failures.add('第 ${i + 1} 行条目标题无规则 ID：${heading.substring(0, heading.length > 20 ? 20 : heading.length)}…');
    }
    final String joined = body.join('\n');
    if (!joined.contains('现象')) {
      failures.add('第 ${i + 1} 行条目缺「现象」');
    }
    if (!joined.contains('修复')) {
      failures.add('第 ${i + 1} 行条目缺「修复」');
    }
    i = j;
  }

  if (entries < 10) failures.add('返工三元组只有 $entries 条（< 10）');

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'entries': entries,
      'withRuleId': withRuleId,
    },
    detail: ok
        ? '§0A.3 $entries 条返工三元组全部「规则 ID → 根因 → 正确做法」齐备，'
            '每条含现象与修复'
        : failures.take(5).join('; '),
  );
}
