/// gate_sprite_paths —— 资源键拼接不许出现双前缀。
///
/// ## 这条门禁来自一次真实的连锁失败
///
/// `app/data/states/*.json` 里 `img.file` 的值是**运行时资源路径**
/// （`sprites/whitebg-f87ef5fb.png`），而多处代码写成
/// `rootBundle.load('sprites/$file')`——拼出来是
/// `sprites/sprites/whitebg-f87ef5fb.png`，必然 miss。
///
/// 后果分两种：
///
/// * **运行时**（`lib/stage/stage.dart`）有 `catch` 兜底，退回裸 `file` 能救回来。
///   功能没坏，但**每张图都先抛一次异常**才走通——既慢，又把「两处约定不一致」
///   彻底藏住，`gate_pixel` 照样 diff=0。
/// * **测试**（`render_probe` / `runtime_bundle` / `load_timing`）没有兜底，
///   直接 `PathNotFoundException` / `Unable to load asset`。
///
/// 触发时机是「重新生成 `assets/data/states/` 之后」——旧副本的 `file` 是裸名，
/// 新生成的带前缀，于是同一份代码一会儿能跑一会儿全红。
///
/// 本门禁查三件事：
///   1. `app/data/states` 里 `img.file` 的形态（带/不带 `sprites/`）；
///   2. `lib/` 里不得出现 `'sprites/$` 这种无保护的拼接（必须先判前缀）；
///   3. `test/` 同理。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// 允许裸拼的位置：变量**本来就是裸 sprite 名**，拼前缀是正确的。
///
/// 判据是「变量来源」而不是「写法」——`lib/render/loader.dart` 里的
/// `name` 来自 `asset_index.json` 的 sprite 名（无目录），而节点数据的
/// `img.file` 是运行时资源路径（带 `sprites/`）。同一个 `'sprites/\$x'`
/// 在前者是正解、在后者是双前缀。
const Set<String> _allowNakedName = <String>{
  'lib/render/loader.dart:217',
  'lib/render/loader.dart:242',
};

const List<String> _states = <String>[
  'entrance', 'catalog', 'star', 'mail', 'reward',
  'talk', 'wikiDialog', 'wikiError', 'bookletCover', 'bookletPage',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_sprite_paths');
  final Directory root = repoRoot();
  final List<String> failures = <String>[];

  // 1) 数据形态
  int withPrefix = 0, bare = 0;
  for (final String state in _states) {
    final File f = File('${root.path}/app/data/states/$state.json');
    if (!f.existsSync()) continue;
    final Object? doc = jsonDecode(f.readAsStringSync());
    if (doc is! Map<String, Object?>) continue;
    final Object? nodes = doc['nodes'];
    if (nodes is! List<Object?>) continue;
    for (final Object? n in nodes) {
      if (n is! Map<String, Object?>) continue;
      final Object? img = n['img'];
      if (img is! Map<String, Object?>) continue;
      final Object? file = img['file'];
      if (file is! String || file.isEmpty) continue;
      if (file.startsWith('sprites/')) {
        withPrefix++;
      } else {
        bare++;
      }
    }
  }

  // 2)/3) 代码里不许裸拼
  final RegExp nakedConcat = RegExp(r"""['"]sprites/\$""");
  for (final String dir in <String>['lib', 'test']) {
    final Directory d = Directory('${root.path}/$dir');
    if (!d.existsSync()) continue;
    for (final FileSystemEntity e in d.listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final List<String> lines = e.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        final String line = lines[i];
        // 去掉行内注释：注释里提到 `sprites/$file` 是在**解释**这个坑
        // （`lib/render/loader.dart` 的白名单说明就是这么写的），
        // 第一版没剥，把说明文字判成了问题。
        final int slash = line.indexOf('//');
        final String code = slash < 0 ? line : line.substring(0, slash);
        if (!nakedConcat.hasMatch(code)) continue;

        // 放行条件一：同一行做了前缀判断。
        if (code.contains('startsWith')) continue;

        // 放行条件二：**前面几行**已经剥过前缀。
        // `test/frame_probe_test.dart` 的写法是
        //   `final String rel = file.startsWith('sprites/') ? file.substring(8) : file;`
        //   `File('sprites/$rel')`
        // 变量名从 `file` 变成 `rel`，同行看不出判断，必须往前看。
        final int from = i - 4 < 0 ? 0 : i - 4;
        final String window = lines.sublist(from, i).join('\n');
        if (window.contains("startsWith('sprites/')")) continue;

        // 放行条件三：白名单——变量来源是**裸 sprite 名**而非 `img.file`。
        // 这些行的拼接方向正确（名字本来没有目录），报出来是误报。
        final String rel = e.path.replaceFirst('${root.path}/', '');
        if (_allowNakedName.contains('$rel:${i + 1}')) continue;
        failures.add('${e.path.replaceFirst('${root.path}/', '')}:${i + 1} '
            '裸拼 sprites/\$file —— 数据里的 file 已带 sprites/ 前缀，'
            '必须先判前缀再拼');
      }
    }
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'filesWithPrefix': withPrefix,
      'filesBare': bare,
      'problems': failures.length,
    },
    detail: ok
        ? '数据里 $withPrefix 个 file 带 sprites/ 前缀、$bare 个裸名；'
            'lib/test 无裸拼（前缀判断齐备）'
        : failures.take(4).join('; '),
  );
}
