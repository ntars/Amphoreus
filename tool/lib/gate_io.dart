/// 门禁脚本公共骨架（手册 §0A.5 / T-M0-05）。
///
/// 三个固定约定，所有 `tool/gate_*.dart` 共用：
///   1. **人类可读**：`PASS <name> <key>=<value> ...`；失败 `FAIL <name> ...`。
///   2. **机器可读**：加 `--json` 时只输出一行 JSON（含 `ok` / `metrics` / `detail`）。
///   3. **退出码**：0 = 通过；1 = 断言失败；2 = 环境未就绪（不许改业务代码绕过）。
///
/// 门禁脚本不允许「查不到就跳过」。判据未实现时用 `detail=skeleton:<卡号>` 显式声明，
/// 而不是输出一个看起来像通过的假数字（手册 R-AMP-19）。
library;

import 'dart:convert';
import 'dart:io';

/// 仓库根：以 `tool/lib/gate_io.dart` 的位置反推，避免依赖 cwd。
Directory repoRoot() {
  final Directory scriptDir = File(Platform.script.toFilePath()).parent;
  // 形如 <root>/tool/lib/gate_io.dart 或 <root>/tool/gate_x.dart
  Directory cursor = scriptDir;
  for (int depth = 0; depth < 4; depth++) {
    if (File('${cursor.path}/pubspec.yaml').existsSync()) return cursor;
    cursor = cursor.parent;
  }
  return Directory.current;
}

class GateCli {
  GateCli._(this.name, this.json, this.options);

  final String name;
  final bool json;
  final Map<String, String> options;

  /// 支持的开关：`--json`、`--state X`、`--scene s1`、`--clip X` 等。
  static GateCli parse(List<String> args, {required String name}) {
    bool json = false;
    final Map<String, String> options = <String, String>{};
    for (int i = 0; i < args.length; i++) {
      final String arg = args[i];
      if (arg == '--json') {
        json = true;
      } else if (arg == '--help' || arg == '-h') {
        stdout.writeln('用法: dart run tool/$name.dart [--json] [--key value ...]');
        exit(0);
      } else if (arg.startsWith('--')) {
        final String key = arg.substring(2);
        if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
          options[key] = args[++i];
        } else {
          options[key] = 'true';
        }
      } else {
        stderr.writeln('未知参数：$arg');
        exit(2);
      }
    }
    return GateCli._(name, json, options);
  }

  String option(String key, [String fallback = '']) => options[key] ?? fallback;

  /// 断言通过/失败。`detail` 写清依据（手册 / 卡号 / 具体数字来源）。
  Never report({
    required bool ok,
    required Map<String, Object?> metrics,
    String? detail,
    int failCode = 1,
  }) {
    if (json) {
      stdout.writeln(jsonEncode(<String, Object?>{
        'gate': name,
        'ok': ok,
        'metrics': metrics,
        if (detail != null) 'detail': detail,
      }));
    } else {
      final String body = metrics.entries
          .map((MapEntry<String, Object?> e) => '${e.key}=${e.value}')
          .join(' ');
      final String line = body.isEmpty ? name : '$name $body';
      stdout.writeln('${ok ? 'PASS' : 'FAIL'} $line${detail == null ? '' : ' detail=$detail'}');
    }
    exit(ok ? 0 : failCode);
  }

  /// 环境未就绪：缺 SDK / 缺素材 / 缺浏览器 / 缺数据。退出码 2，不许当成断言失败。
  Never environmentError(String message) {
    if (json) {
      stdout.writeln(jsonEncode(<String, Object?>{
        'gate': name,
        'ok': false,
        'environment': true,
        'detail': message,
      }));
    } else {
      stderr.writeln('ENV $name: $message');
    }
    exit(2);
  }
}

/// 读 JSON 数组文件；缺失返回 null（由调用方决定算环境问题还是断言失败）。
List<dynamic>? readJsonList(Directory root, String relativePath) {
  final File file = File('${root.path}/$relativePath');
  if (!file.existsSync()) return null;
  final Object? decoded = jsonDecode(file.readAsStringSync());
  return decoded is List<dynamic> ? decoded : null;
}

/// 读 JSON 对象文件；缺失返回 null。
Map<String, dynamic>? readJsonMap(Directory root, String relativePath) {
  final File file = File('${root.path}/$relativePath');
  if (!file.existsSync()) return null;
  final Object? decoded = jsonDecode(file.readAsStringSync());
  return decoded is Map<String, dynamic> ? decoded : null;
}
