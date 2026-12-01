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

String _relative(Directory root, File file) =>
    file.path.substring(root.path.length + 1).replaceAll(r'\', '/');

String _hash(File file) => sha256Hex(file.readAsBytesSync());

void main(List<String> args) {
  final bool seal = args.contains('--seal');
  final bool verify = args.contains('--verify');
  final Directory root = repoRoot();
  final File ledger = File('${root.path}/$_ledgerPath');

  if (seal) {
    String reason = 'reseal';
    final int index = args.indexOf('--reason');
    if (index >= 0 && index + 1 < args.length) reason = args[index + 1];

    final List<File> files = _sealedFiles(root);
    if (files.isEmpty) {
      stderr.writeln('没有可封存的文件');
      exit(2);
    }
    final StringBuffer buffer = StringBuffer();
    for (final File file in files) {
      buffer.writeln('${_hash(file)}  ${_relative(root, file)}');
    }
    ledger.writeAsStringSync(buffer.toString());
    File('${root.path}/$_logPath').writeAsStringSync(
      '${DateTime.now().toUtc().toIso8601String()} seal files=${files.length} reason="$reason"\n',
      mode: FileMode.append,
    );
    stdout.writeln('SEALED files=${files.length} ledger=$_ledgerPath');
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
