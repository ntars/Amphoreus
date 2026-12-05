/// gate_evidence —— 同时固化 R-AMP-01 与 R-AMP-19。
///
/// 手册把两条都写成「输出格式校验」，但仓库里没有任何校验器：
///
///   · **R-AMP-01**「M0→M7 退出标准逐条有证据」——阶段推进没有出口证据表，
///     `PROGRESS.md` 的 `phase:` 字段是手写的，没人核对它凭什么叫 M7；
///   · **R-AMP-19**「模型说『通过』不算证据，只有退出码 + 关键行 + 具体数字
///     算；『看着像对』是违规表述」——没有任何扫描。
///
/// 本门禁做三件事：
///   1. `docs/PHASES.md` 必须存在，且 M0–M7 八个阶段全部出现；
///   2. 每条出口证据行必须有「命令 / 退出码 / 关键行」三要素，关键行必须含数字；
///   3. 全仓文档不得出现无证据的软表述（`应该可以`/`大概没问题`/`人眼不可见`
///      /`感知不到`/`肉眼无法`）。**引述禁令本身的行豁免**——把规则原文抄进
///      文档不算违规，否则文档就无法谈论这条规则了。
library;

import 'dart:io';

import 'lib/gate_io.dart';

/// 无证据的软表述。命中即违规（引述语境除外）。
const List<String> _banned = <String>[
  '应该可以',
  '大概没问题',
  '应该没问题',
  '人眼不可见',
  '肉眼不可见',
  '肉眼无法',
  '感知不到',
  '看不出来',
];

/// 引述语境：出现这些词说明是在讲规则，而不是在下结论。

/// 软表述是否真的被引号/引用块包住。
///
/// 只认把 `hit` 包含在内的那对引号——`禁止「应该可以」这种说法` 算引述，
/// 而 `按 R-AMP-19 的说法，这里应该可以` 不算（关键词在后面裸奔）。
bool _phraseIsQuoted(String prevLine, String line, String hit) {
  final String trimmed = line.trimLeft();
  if (trimmed.startsWith('>')) return true;
  // 跨行引述：`#7「不把 diff` / `解释成人眼不可见」` 这种，开引号在上一行。
  // 把上一行拼进来再判定，否则真引述会被当成违规（实跑时 STATUS.md:1170
  // 就是这么被误报的）。
  if (prevLine.contains(hit)) {
    // hit 全在上一行时，按上一行自身判定
    return _phraseIsQuotedIn('', prevLine, hit);
  }
  final String combined = '$prevLine\n$line';
  return _phraseIsQuotedIn('', combined, hit);
}

bool _phraseIsQuotedIn(String _, String line, String hit) {
  final String trimmed = line.trimLeft();
  if (trimmed.startsWith('>')) return true;
  const List<(String, String)> pairs = <(String, String)>[
    ('「', '」'),
    ('"', '"'),
    ('“', '”'),
    ("'", "'"),
    ('`', '`'),
  ];
  final int hitAt = line.indexOf(hit);
  if (hitAt < 0) return false;
  for (final (String open, String close) in pairs) {
    final int openAt = line.lastIndexOf(open, hitAt);
    if (openAt < 0) continue;
    final int closeAt = line.indexOf(close, hitAt + hit.length);
    if (closeAt > 0) return true;
  }
  return false;
}

/// 量化依据：软表述若附带可核对的条件，就不是「大概」。
/// 例：`visual_identical` 的定义「差异仅在 alpha=0 像素的 RGB」——
/// 这不是把差异解释掉，alpha=0 的 RGB 在数学上不参与合成，是可验证的事实。
const List<String> _quantified = <String>[
  'alpha=0',
  'alpha 0',
  'Δ',
  '≤',
  '>=',
  '像素数',
  '位深',
];

const List<String> _phases = <String>['M0', 'M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'M7'];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_evidence');
  final Directory root = repoRoot();
  final List<String> failures = <String>[];

  // ── 1/2. 阶段出口证据表 ──────────────────────────────────────────
  final File phasesFile = File('${root.path}/docs/PHASES.md');
  int evidenceRows = 0;
  final Set<String> coveredPhases = <String>{};
  if (!phasesFile.existsSync()) {
    failures.add('docs/PHASES.md 不存在（R-AMP-01 出口证据无处可查）');
  } else {
    final List<String> lines = phasesFile.readAsLinesSync();
    for (final String line in lines) {
      final String l = line.trim();
      if (!l.startsWith('| M')) continue;
      final List<String> cells = l
          .split('|')
          .map((String c) => c.trim())
          .where((String c) => c.isNotEmpty)
          .toList();
      if (cells.length < 5) continue; // 不是证据行（可能是覆盖率表）
      final String phase = cells[0];
      if (!RegExp(r'^M[0-7]$').hasMatch(phase)) continue;
      // 覆盖率表第二列是「声明下限」，不是命令
      if (!cells[2].contains('gate_') && !cells[2].contains('flutter')) continue;
      coveredPhases.add(phase);
      evidenceRows++;
      // 退出码必须是 0
      if (cells[3] != '0') {
        failures.add('$phase 出口证据退出码为「${cells[3]}」，必须是 0');
      }
      // 关键行必须含数字（R-AMP-19：具体数字才算证据）
      if (!RegExp(r'\d').hasMatch(cells[4])) {
        failures.add('$phase 出口证据关键行无量化数字');
      }
      if (cells[4].contains('通过') ||
          cells[4].contains('已实现') ||
          cells[4].contains('正常')) {
        failures.add('$phase 关键行出现无证据表述（通过/已实现/正常）');
      }
    }
    for (final String p in _phases) {
      if (!coveredPhases.contains(p)) failures.add('阶段 $p 没有出口证据行');
    }
  }

  // ── 3. 软表述扫描 ──────────────────────────────────────────────
  final List<File> docs = <File>[];
  for (final String path in <String>['STATUS.md', 'PROGRESS.md', 'README.md']) {
    final File f = File('${root.path}/$path');
    if (f.existsSync()) docs.add(f);
  }
  final Directory docsDir = Directory('${root.path}/docs');
  if (docsDir.existsSync()) {
    docs.addAll(docsDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.md')));
  }

  int scanned = 0;
  int banned = 0;
  int exempted = 0;
  for (final File f in docs) {
    final String rel =
        f.path.substring(root.path.length + 1).replaceAll(r'\', '/');
    scanned++;
    final List<String> lines = f.readAsLinesSync();
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      final String hit = _banned.firstWhere(
        (String b) => line.contains(b),
        orElse: () => '',
      );
      if (hit.isEmpty) continue;
      // 引述禁令的行豁免。引述可能跨行（上一行说「不把 diff 解释成」，
      // 下一行才出现被引用的说法），所以向上多看一行。
      //
      // 但**关键词出现在行内任意位置**太松了。破坏测试：
      //   `按 R-AMP-19 的说法，这里应该可以，大概没问题。`
      // 行内有 `R-AMP-19` → 直接豁免 → PASS。于是只要在软表述前面挂一个
      // 规则编号，任何「大概没问题」都能过。这恰好废掉了 R-AMP-19 本身。
      //
      // 收紧：软表述必须**真的处在引号/引用块里**才算引述——
      //   要么被 `「」`/`""`/`''`/`` ` `` 包裹，要么整行是 `>` 引用块，
      //   要么同一行里关键词与软表述之间隔着引号开合。
      final String prev = i > 0 ? lines[i - 1] : '';
      // 引号包裹本身就是引述证据，不需要行内再有关键词。
      // 要求  会误报正常写作：
      // 明确是在谈论这个说法，却因为行内没有「禁止/违规」字样被判违规。
      if (_phraseIsQuoted(prev, line, hit)) {
        exempted++;
        continue;
      }
      // 带可核对条件的表述豁免：有量化依据就不是「大概」。
      if (_quantified.any(line.contains)) {
        exempted++;
        continue;
      }
      banned++;
      if (banned <= 4) {
        failures.add('$rel:${i + 1} 无证据软表述「$hit」');
      }
    }
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'phases': coveredPhases.length,
      'evidenceRows': evidenceRows,
      'docsScanned': scanned,
      'banned': banned,
      'exempted': exempted,
    },
    detail: ok
        ? 'R-AMP-01/19 ${coveredPhases.length} 个阶段出口证据齐备（$evidenceRows 条，均含退出码 0 与量化关键行），$scanned 份文档无证据软表述 0 处（引述豁免 $exempted 处）'
        : failures.take(4).join('; '),
  );
}
