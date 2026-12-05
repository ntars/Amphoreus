/// acceptance —— 验收命令哈希台账（手册 §0A.6）。
///
/// 目的：拦住「改测试 / 改基准图让门禁变绿」这类作弊。台账记录所有门禁脚本、
/// 基准图、黄金采样文件的 sha256；改任何一项都必须 `--seal` 重封并在
/// `ACCEPTANCE.log` 留下理由（手册要求人工签字）。
///
///   dart run tool/acceptance.dart --seal --reason "T-M0-05 初始封存"
///   dart run tool/acceptance.dart --verify
///
/// 退出码：0 全部 OK / 1 有 MODIFIED / NEW / MISSING / 2 台账缺失（未 seal）。
library;

import 'dart:io';

import 'lib/gate_io.dart';
import 'lib/sha256.dart';

const String _ledgerPath = 'ACCEPTANCE.sha256';
const String _logPath = 'ACCEPTANCE.log';

/// 封存范围：门禁与工具脚本 + 基准图 + 黄金采样。
List<File> _sealedFiles(Directory root) {
  final List<File> files = <File>[];
  final Directory toolDir = Directory('${root.path}/tool');
  if (toolDir.existsSync()) {
    files.addAll(toolDir
        .listSync(recursive: true)
        .whereType<File>()
        // `.py` 必须登记。`verify_anim_curves.py`、`verify_save.py`、
        // `gen_geometry_data.py`、`render_official_ref.py` 这些**就是判据本体**：
        // 门禁只是壳子，真正的计算与断言在 Python 里。改了它们等于改门禁，
        // 而台账此前只收 `.dart` 与 `.mjs`，30 个 `.py` **一个都没有**。
        //
        // 这与前面把 `.mjs` 纳入台账的理由一模一样（`audit_no_screenshots.mjs`
        // 是 R-AMP-14 的唯一判定入口）。同一条道理只落在一半文件上，等于没落。
        .where((File f) =>
            (f.path.endsWith('.dart') ||
                f.path.endsWith('.mjs') ||
                f.path.endsWith('.py')) &&
            // `.mjs` 审计脚本（如 `audit_no_screenshots.mjs`）也是验收资产：
            // 它们是 R-AMP-14 的唯一判定入口，改掉等于改门禁。
            //
            // 排除 `dart run` 在 `tool/` 下留下的临时文件（`tmpbvzobd_3.dart`
            // 这类）。它们随进程生灭，登记进台账会让 verify 随机失败——
            // 台账一旦「偶尔红」就会被当成噪声忽略，机制随即失效。
            !_isTempDart(f.uri.pathSegments.last)));
  }
  // `test/**.dart` 必须登记：手册 0A.6 说这条规则拦的正是
  // 「`expect(diffRate, lessThan(1.0))` 被改成 `lessThan(2.0)`」——
  // 那些断言全在 `test/` 里。此前只登记 `tool/`，改测试期望值完全无痕。
  final Directory testDir = Directory('${root.path}/test');
  if (testDir.existsSync()) {
    files.addAll(testDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart')));
  }
  // `lib/**.dart` 是**产品本体**，此前完全不在台账里。
  //
  // 实测：往 `lib/stage/stage.dart` 末尾追加一行注释，`--verify` 照样 exit=0
  // ——趁手改一下 painter 的绘制顺序、PRNG 的位移常量、或把 R-AMP-04 的阻断页
  // 拿掉，台账一声不响。而 `tool/` 和 `test/` 动一个字节就红。
  //
  // 这个不对称很危险：能造假的改动（改断言期望值）被盯死，真正的交付代码
  // 反而没有记录。R-AMP-18 要求「每次改动后必须重跑编译 + 相关门禁，且比对
  // 产物时间戳」——没有 `lib/` 的哈希，这句「比对」就无从谈起。
  //
  // 唯一需要留意的是生成文件（`lib/states/state_data.dart` 由
  // `tool/build_states.dart` 产出）：生成器一跑台账就红，这是**正确**的
  // 反应——它说明产物变了，该 reseal 并说明原因。
  final Directory libDir = Directory('${root.path}/lib');
  if (libDir.existsSync()) {
    files.addAll(libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart')));
  }
  for (final String dir in <String>['test/baseline', 'test/golden']) {
    final Directory target = Directory('${root.path}/$dir');
    if (target.existsSync()) {
      files.addAll(target.listSync(recursive: true).whereType<File>());
    }
  }
  files.sort((File a, File b) => _relative(root, a).compareTo(_relative(root, b)));
  return files;
}

/// `dart run` 的临时脚本：`tmp` + 随机串 + `_数字` + `.dart`。
bool _isTempDart(String name) =>
    RegExp(r'^tmp[A-Za-z0-9]+_\d+\.dart$').hasMatch(name);

String _relative(Directory root, File file) =>
    file.path.substring(root.path.length + 1).replaceAll(r'\', '/');

String _hash(File file) => sha256Hex(file.readAsBytesSync());

void main(List<String> args) {
  final bool seal = args.contains('--seal');
  final bool verify = args.contains('--verify');
  final Directory root = repoRoot();
  final File ledger = File('${root.path}/$_ledgerPath');

  if (seal) {
    String reason = '';
    final int index = args.indexOf('--reason');
    if (index >= 0 && index + 1 < args.length) reason = args[index + 1].trim();

    // 不许用占位理由封存：`reseal` 这类空话等于没有记账。
    // 手册 0A.6 要的是「改这些文件必须同时追加一行理由」——理由必须说明改了什么。
    if (reason.length < 8) {
      stderr.writeln('seal 必须用 --reason 写清改了什么（至少 8 个字符）');
      exit(2);
    }

    final List<File> files = _sealedFiles(root);
    if (files.isEmpty) {
      stderr.writeln('没有可封存的文件');
      exit(2);
    }

    // 封存前先与旧台账比一遍，把「这次到底动了哪些文件」写进日志。
    // 此前 `--seal` 直接覆盖台账、日志只留一句 `reason="reseal"`，
    // 谁改了什么完全无痕——这正是本机制要防的事。
    final Map<String, String> previous = <String, String>{};
    if (ledger.existsSync()) {
      for (final String line in ledger.readAsLinesSync()) {
        final String trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
        final int split = trimmed.indexOf('  ');
        if (split <= 0) continue;
        previous[trimmed.substring(split + 2)] = trimmed.substring(0, split);
      }
    }

    final StringBuffer buffer = StringBuffer();
    final List<String> changed = <String>[];
    for (final File file in files) {
      final String rel = _relative(root, file);
      final String digest = _hash(file);
      buffer.writeln('$digest  $rel');
      final String? old = previous[rel];
      if (old == null) {
        changed.add('NEW $rel');
      } else if (old != digest) {
        changed.add('MODIFIED $rel');
      }
    }
    for (final String rel in previous.keys) {
      if (!files.any((File f) => _relative(root, f) == rel)) {
        changed.add('REMOVED $rel');
      }
    }

    ledger.writeAsStringSync(buffer.toString());
    final String stamp = DateTime.now().toUtc().toIso8601String();
    final StringBuffer logLine = StringBuffer(
      '$stamp seal files=${files.length} changed=${changed.length} reason="$reason"',
    );
    for (final String c in changed) {
      logLine.write('\n  $stamp   $c');
    }
    logLine.write('\n');
    File('${root.path}/$_logPath').writeAsStringSync(
      logLine.toString(),
      mode: FileMode.append,
    );
    stdout.writeln(
        'SEALED files=${files.length} changed=${changed.length} ledger=$_ledgerPath');
    for (final String c in changed) {
      stdout.writeln('  $c');
    }
    exit(0);
  }

  if (!verify) {
    stderr.writeln('用法: dart run tool/acceptance.dart --seal [--reason "..."] | --verify');
    exit(2);
  }

  if (!ledger.existsSync()) {
    stderr.writeln('台账不存在：$_ledgerPath（先跑 --seal）');
    exit(2);
  }

  final Map<String, String> recorded = <String, String>{};
  for (final String line in ledger.readAsLinesSync()) {
    final String trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final int split = trimmed.indexOf('  ');
    if (split <= 0) continue;
    recorded[trimmed.substring(split + 2)] = trimmed.substring(0, split);
  }

  final List<File> files = _sealedFiles(root);
  final Map<String, File> onDisk = <String, File>{
    for (final File file in files) _relative(root, file): file,
  };

  int bad = 0;
  final List<String> lines = <String>[];
  for (final MapEntry<String, String> entry in recorded.entries) {
    final File? file = onDisk[entry.key];
    if (file == null) {
      lines.add('${entry.key.padRight(40)}MISSING');
      bad++;
      continue;
    }
    if (_hash(file) == entry.value) {
      lines.add('${entry.key.padRight(40)}OK');
    } else {
      lines.add('${entry.key.padRight(40)}MODIFIED (未登记)');
      bad++;
    }
  }
  for (final String path in onDisk.keys) {
    if (!recorded.containsKey(path)) {
      lines.add('${path.padRight(40)}NEW (未登记)');
      bad++;
    }
  }

  lines.sort();
  for (final String line in lines) {
    stdout.writeln('  $line');
  }
  stdout.writeln('${bad == 0 ? 'OK' : 'FAILED'} files=${recorded.length} problems=$bad');
  exit(bad == 0 ? 0 : 1);
}
