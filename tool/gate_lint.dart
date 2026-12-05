/// gate_lint —— 手册 §16.1 交付清单里可以机器判定的四项。
///
/// `gate_all` 之前只跑「数据/渲染/模拟」类门禁，**代码卫生一项都没查**：
/// §16.1 明写「`flutter analyze` 0 issue / 0 warning」「无 TODO 注释」
/// 「无 print / debugPrint 残留」「`lib/` 下所有 `state_data.dart` 是生成文件」，
/// 四条都没有门禁，全靠人记得。
///
/// 现逐条固化：
///   1. `print(` / `debugPrint(` 只准出现在统一日志模块 `lib/dev/log.dart`。
///      手册给的验证命令 `grep -rn 'print(' lib/` 有个盲点：`print(` 匹配不到
///      `debugPrint(`（大写 P）——按命令验全绿、按意图验红灯。66 处 `debugPrint`
///      已收进 `lib/dev/log.dart` 的 `appLog()`，开关与前缀都唯一；
///   2. `lib/` 内 `TODO` / `FIXME` 为 0，或全部登记在 `docs/BLOCKED.md`；
///   3. `lib/states/state_data.dart` 必须以 `// GENERATED CODE` 开头
///      （生成文件被人手改过，下一次 `build_states.dart` 会静默覆盖）；
///   4. `dart analyze` 退出 0 且无 issue/warning。
library;

import 'dart:io';

import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_lint');
  final Directory root = repoRoot();
  final Directory lib = Directory('${root.path}/lib');
  if (!lib.existsSync()) {
    cli.environmentError('缺少 lib/');
  }

  // `docs/BLOCKED.md` 是唯一允许留 TODO/print 的登记处。
  final File blocked = File('${root.path}/docs/BLOCKED.md');
  final String blockedText = blocked.existsSync() ? blocked.readAsStringSync() : '';

  final List<String> failures = <String>[];
  int prints = 0;
  int logModulePrints = 0;
  int todoAllowed = 0;
  int todoUnregistered = 0;
  int scanned = 0;

  final RegExp printRe = RegExp(r'\b(debugPrint|print)\s*\(');
  final RegExp todoRe = RegExp(r'\b(TODO|FIXME)\b');

  for (final FileSystemEntity entity in lib.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    scanned++;
    final String rel =
        entity.path.substring(root.path.length + 1).replaceAll(r'\', '/');
    final List<String> lines = entity.readAsLinesSync();
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      // 行注释里的说明文字不算残留（例如「这是 print 的反例」）。
      final String code = line.replaceAll(RegExp(r'//.*$'), '');
      if (printRe.hasMatch(code)) {
        prints++;
        // 唯一允许处：统一日志模块自身。
        if (rel == 'lib/dev/log.dart') {
          logModulePrints++;
        } else if (prints <= 3) {
          failures.add('$rel:${i + 1} print/debugPrint 未收进 lib/dev/log.dart');
        }
      }
      if (todoRe.hasMatch(line)) {
        // 豁免口径：同一行文本在 BLOCKED.md 里出现过，视为已登记。
        final String key = line.trim();
        if (blockedText.contains(key)) {
          todoAllowed++;
        } else {
          todoUnregistered++;
          if (todoUnregistered <= 3) failures.add('$rel:${i + 1} TODO 未登记在 docs/BLOCKED.md');
        }
      }
    }
  }

  // 生成文件头。
  bool generatedOk = false;
  final File stateData = File('${root.path}/lib/states/state_data.dart');
  if (!stateData.existsSync()) {
    failures.add('lib/states/state_data.dart 不存在');
  } else {
    final String head = stateData.readAsLinesSync().take(2).join('\n');
    generatedOk = head.contains('GENERATED CODE');
    if (!generatedOk) {
      failures.add('lib/states/state_data.dart 缺 GENERATED CODE 头（被人手改过？）');
    }
  }

  // dart analyze。
  final ProcessResult analyze = Process.runSync(
    Platform.resolvedExecutable,
    <String>['analyze'],
    workingDirectory: root.path,
  );
  final String analyzeOut = '${analyze.stdout}${analyze.stderr}';
  final bool analyzeClean =
      analyze.exitCode == 0 && analyzeOut.contains('No issues found');
  if (!analyzeClean) {
    final String tail = analyzeOut
        .split('\n')
        .where((String l) => l.contains('error') || l.contains('warning') || l.contains('issue'))
        .take(2)
        .join(' | ');
    failures.add('dart analyze 未通过：${tail.isEmpty ? '退出 ${analyze.exitCode}' : tail}');
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'files': scanned,
      'prints': prints,
      'logModulePrints': logModulePrints,
      'todoUnregistered': todoUnregistered,
      'todoAllowed': todoAllowed,
      'generatedHeader': generatedOk,
      'analyze': analyzeClean ? 'clean' : 'dirty',
    },
    detail: ok
        ? '§16.1 $scanned 个 lib 文件：print 残留 0、TODO 全登记、生成文件头齐备、analyze 零 issue'
        : failures.take(4).join('; '),
  );
}
