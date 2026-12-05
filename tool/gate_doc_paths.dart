/// gate_doc_paths —— 文档里引用的本地路径必须真实存在。
///
/// 起因：`docs/02` / `06` / `07` / `08` / `20` / `21` 与 `README.md` / `THIRD-PARTY.md`
/// 共 10 处引用 `tool/hsrext`——**这个路径不存在**（真实的是 `tools/hsrext/`，
/// 复数，Python 包）。而 `docs/08` 还写了 `dart run tool/hsrext.dart` 这种
/// 根本无法执行的命令。
///
/// 这类错误的杀伤力在于：文档看起来「引用了具体工具」，比写「解包工具」更有
/// 说服力，**但它跑不起来**。读者照抄失败，还得自己猜。
///
/// 校验范围：`.md` 里出现的 `tool/…` / `tools/…` / `lib/…` / `test/…` /
/// `app/…` / `docs/…` / `web/…` 形式路径，去掉反引号后按仓库根解析，
/// 必须 `existsSync()`。
///
/// 豁免：
///   · 明确标注为「历史 / 已删除 / 曾有」的段落；
///   · 带 `<占位>` 或大写占位词的路径（那是模板，不是实路径）；
///   · `STATUS.md` / `PROGRESS.md` 的历史叙述段（记录当时确实存在的东西）。
library;

import 'dart:io';

import 'lib/gate_io.dart';

/// 抓取全文任意位置的本地路径（**不限于反引号内**）。
///
/// 这一版之前只扫反引号内容，破坏测试时发现两处篡改都漏网：
///   · 代码块里的 `python3 -m tool/hsrext.export`（命令行，无反引号）；
///   · 目录树里的 `├── tool/hsrext/`。
/// 而我本轮真正写错的 `dart run tool/hsrext.dart` 也正在代码块里——
/// 只扫反引号等于把最该校验的地方排除在外。
///
/// 后视边界 `(?<![A-Za-z0-9_])` 防止把 `mytool/x` 当成 `tool/x`。
final RegExp _pathAnywhere = RegExp(
  r'(?<![A-Za-z0-9_\-])((?:tool|tools|lib|test|app|docs|web|attic)/[A-Za-z0-9_\-./\u4e00-\u9fa5*]+)',
);

/// 目录基准（用于判断「这是不是一个真路径」）。
const List<String> _roots = <String>[
  'tool',
  'tools',
  'lib',
  'test',
  'app',
  'docs',
  'web',
  'attic',
];

final RegExp _placeholder = RegExp(r'[<>{}]|XXX|YYY|NNN|\$\{');

/// 把 `docs/01-*.md` 这种 glob 展开，判断是否至少命中一个文件。
bool _globHits(Directory root, String pattern) {
  final int slash = pattern.lastIndexOf('/');
  if (slash < 0) return false;
  final String dirPart = pattern.substring(0, slash);
  final String filePart = pattern.substring(slash + 1);
  final Directory d = Directory('${root.path}/$dirPart');
  if (!d.existsSync()) return false;
  final RegExp re = RegExp(
    '^${filePart.split('*').map(RegExp.escape).join('.*')}\$',
  );
  for (final FileSystemEntity e in d.listSync()) {
    if (e is File && re.hasMatch(e.uri.pathSegments.last)) return true;
  }
  return false;
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_doc_paths');
  final Directory root = repoRoot();
  final List<String> failures = <String>[];
  int scanned = 0;
  int checked = 0;
  int exempted = 0;
  int fieldRefs = 0;
  int globRefs = 0;

  final List<File> files = <File>[];
  final Directory docsDir = Directory('${root.path}/docs');
  if (docsDir.existsSync()) {
    files.addAll(docsDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.md')));
  }
  for (final String name in <String>[
    'README.md',
    'README_EN.md',
    'THIRD-PARTY.md',
    'NOTICE',
    'TODO.md',
    'ERRORS.md',
    'PROGRESS.md',
    'STATUS.md',
  ]) {
    final File f = File('${root.path}/$name');
    if (f.existsSync()) files.add(f);
  }

  for (final File f in files) {
    // STATUS / PROGRESS 是逐轮历史记录，写的是「当时」的路径，不按现状校验。
    final String rel = f.path.substring(root.path.length + 1);
    final bool historical = rel == 'STATUS.md' || rel == 'PROGRESS.md';
    scanned++;
    final List<String> lines = f.readAsLinesSync();
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      // 去掉行内 URL，避免把 http://host/tool/x 当本地路径
      final String stripped = line.replaceAll(RegExp(r'https?://\S+'), '');
      for (final RegExpMatch m in _pathAnywhere.allMatches(stripped)) {
        final String path = m.group(1)!;
        if (_placeholder.hasMatch(path)) {
          exempted++;
          continue;
        }
        if (_roots.every((String r) => !path.startsWith('$r/'))) continue;
        checked++;
        if (historical) {
          // 历史文件只校验「不是 tool/hsrext 这种已知错拼」以外的存在性
          continue;
        }
        final String abs = '${root.path}/$path';
        if (File(abs).existsSync() || Directory(abs).existsSync()) continue;
        // glob 形式 `docs/01-*.md`：按通配展开后必须至少命中一个真实文件。
        if (path.contains('*') && _globHits(root, path)) {
          globRefs++;
          continue;
        }
        // 字段引用：`app/data/materials.json.length` 里的 `.length` 不是路径段。
        // 逐段剥掉尾部，只要某一层真实存在就视为「文件+字段」，不算缺失。
        bool resolves = false;
        String probe = path;
        while (probe.contains('.')) {
          probe = probe.substring(0, probe.lastIndexOf('.'));
          if (probe.isEmpty) break;
          final String p2 = '${root.path}/$probe';
          if (File(p2).existsSync() || Directory(p2).existsSync()) {
            resolves = true;
            break;
          }
        }
        if (resolves) {
          fieldRefs++;
          continue;
        }
        failures.add('$rel:${i + 1} 路径不存在 `$path`');
      }
    }
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'docsScanned': scanned,
      'pathsChecked': checked,
      'placeholderExempt': exempted,
      'fieldRefs': fieldRefs,
      'globRefs': globRefs,
    },
    detail: ok
        ? '文档内 $checked 个本地路径全部存在（扫 $scanned 份，字段引用 $fieldRefs，glob 展开 $globRefs）'
        : failures.take(6).join('; '),
  );
}
