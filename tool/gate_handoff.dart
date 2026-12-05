/// gate_handoff —— R-AMP-20（交接没有「下一条命令」就算未完成）。
///
/// 手册 §5.5 的硬要求：每轮结束必须更新 `PROGRESS.md` 四段
/// （状态 / 断点 / 阻塞 / 证据），**断点段必须有两行完整可粘贴命令**。
/// 此前这条只有口头约定，`PROGRESS.md` 只是一串 `### T-Mx-NN` 任务日志，
/// 没有四段结构，也没有任何机器判定。
///
/// 现校验：
///   1. 存在 `## 当前交接` 区块；
///   2. 区块内有 `### 状态` / `### 断点` / `### 阻塞` / `### 证据` 四段且非空；
///   3. 断点段内有 ``` 围栏代码块，块内至少两条非空、非注释命令
///      （「下一条命令」的复数要求——只有一条说明没想清下一步该验什么）；
///   4. 证据段含至少一条可核对的量化结果（含数字）。
library;

import 'dart:io';

import 'lib/gate_io.dart';

const List<String> _sections = <String>['状态', '断点', '阻塞', '证据'];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_handoff');
  final Directory root = repoRoot();
  final File file = File('${root.path}/PROGRESS.md');
  if (!file.existsSync()) {
    cli.environmentError('缺少 PROGRESS.md');
  }
  final List<String> lines = file.readAsLinesSync();
  final List<String> failures = <String>[];

  // 取最后一个 `## 当前交接`（最新的交接在最前，但允许历史区块存在）。
  int start = -1;
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].trimLeft().startsWith('## 当前交接')) {
      start = i;
      break;
    }
  }
  if (start < 0) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'sections': 0, 'commands': 0},
      detail: 'R-AMP-20 PROGRESS.md 缺 `## 当前交接` 区块（四段交接）',
    );
  }

  // 区块到下一个 `## ` 标题为止。
  int end = lines.length;
  for (int i = start + 1; i < lines.length; i++) {
    if (lines[i].startsWith('## ')) {
      end = i;
      break;
    }
  }

  final Map<String, int> bodyLines = <String, int>{};
  final Map<String, StringBuffer> bodies = <String, StringBuffer>{};
  String? current;
  for (int i = start + 1; i < end; i++) {
    final String line = lines[i];
    if (line.startsWith('### ')) {
      current = line.substring(4).trim();
      bodies[current] = StringBuffer();
      bodyLines[current] = 0;
      continue;
    }
    if (current != null) {
      if (line.trim().isNotEmpty) {
        bodyLines[current] = (bodyLines[current] ?? 0) + 1;
      }
      bodies[current]!.writeln(line);
    }
  }

  for (final String name in _sections) {
    if (!bodies.containsKey(name)) {
      failures.add('缺 `### $name` 段');
    } else if ((bodyLines[name] ?? 0) == 0) {
      failures.add('`### $name` 段为空');
    }
  }

  // 断点段：围栏代码块内的可粘贴命令。
  final String breakpoint = bodies['断点']?.toString() ?? '';
  int commands = 0;
  bool inFence = false;
  for (final String line in breakpoint.split('\n')) {
    final String trimmed = line.trim();
    if (trimmed.startsWith('```')) {
      inFence = !inFence;
      continue;
    }
    if (!inFence) continue;
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    commands++;
  }
  if (commands < 2) {
    failures.add('断点段只有 $commands 条可粘贴命令（R-AMP-20 要求 ≥2）');
  }

  // 「可粘贴」不能只是「非空行」。
  //
  // 破坏测试：把两条真命令换成 `nonexistent_cmd_alpha --flag` 与
  // `nonexistent_cmd_beta --flag`，门禁照样 PASS（commands=2）——它数的是行，
  // 不是命令。R-AMP-20 的原话是「交接没有『下一条命令』就算未完成」，
  // 而复制过去根本跑不起来的东西显然不算下一条命令。
  //
  // 判据：每条命令的首个 token 必须是已知可执行程序，或是一个真实存在的
  // 仓库内路径（`./tool/x.dart` 这类）。
  const Set<String> knownExec = <String>{
    'cd', 'dart', 'flutter', 'python3', 'python', 'git', 'bash', 'sh',
    'timeout', 'node', 'pnpm', 'npm', 'make', 'curl', 'jq', 'rg', 'grep',
    'sed', 'awk', 'ls', 'cat', 'rm', 'cp', 'mv', 'mkdir', 'du', 'wc',
    'tail', 'head', 'tee', 'sort', 'uniq', 'cut', 'tr', 'echo', 'printf',
    'find', 'xargs', 'test', 'export', 'source', 'set', 'true', 'false',
    'sleep', 'diff', 'sha256sum', 'shasum', 'md5sum', 'tar', 'unzip',
    'file', 'stat', 'touch', 'chmod', 'command', 'which',
  };
  final List<String> badCommands = <String>[];
  inFence = false;
  for (final String line in breakpoint.split('\n')) {
    final String trimmed = line.trim();
    if (trimmed.startsWith('```')) {
      inFence = !inFence;
      continue;
    }
    if (!inFence || trimmed.isEmpty || trimmed.startsWith('#')) continue;
    // `cd X && dart run ...`：按 `&&` / `;` / `|` 切段，每段首 token 都要合法。
    final List<String> parts =
        trimmed.split(RegExp(r'&&|\|\||;|\|')).map((String e) => e.trim()).toList();
    for (final String part in parts) {
      if (part.isEmpty) continue;
      final String head = part.split(' ').first;
      if (knownExec.contains(head)) continue;
      if (head.startsWith('./') &&
          File('${root.path}/${head.substring(2)}').existsSync()) {
        continue;
      }
      badCommands.add(head);
    }
  }
  if (badCommands.isNotEmpty) {
    failures.add('断点段有 ${badCommands.length} 个条目首个 token 不是可执行命令：'
        '${badCommands.take(3).join(', ')}——复制过去跑不起来，不算「下一条命令」');
  }

  // 证据段必须有量化结果。
  final String evidence = bodies['证据']?.toString() ?? '';
  final bool quantified = RegExp(r'\d').hasMatch(evidence);
  if (!quantified) {
    failures.add('证据段没有量化结果（须含具体数字）');
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'sections': _sections.where(bodies.containsKey).length,
      'commands': commands,
      'quantified': quantified,
    },
    detail: ok
        ? 'R-AMP-20 四段交接齐备，断点段 $commands 条可粘贴命令，证据段含量化结果'
        : failures.take(4).join('; '),
  );
}
