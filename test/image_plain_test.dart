/// `img.plain` 与 `ImageComp.isPlaceholder` 的等价性。
///
/// 数据里 35 个节点带 `plain: true`，而 `ImageComp` **没有** `plain` 字段——
/// `gate_field_usage` 因此把它报成「无人读的字段」。这不是漏接：
/// `plain` 是提取器写的「这个 Image 没有 sprite」标记，
/// `isPlaceholder`（`src/sprite/file` 全空）从原始字段推导同一件事，
/// 后者更可靠——它不依赖提取器多写一个布尔值。
///
/// 但「等价」不能靠嘴说。这份测试逐节点验证：
/// 十态里凡是 `plain == true` 的节点，`isPlaceholder` 必须为真；反之亦然。
/// 只要有一处不等价，白名单就失去依据，`gate_field_usage` 的豁免就是在撒谎。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:amphoreus/models/node.dart';

const List<String> states = <String>[
  'entrance', 'catalog', 'star', 'mail', 'reward',
  'talk', 'wikiDialog', 'wikiError', 'bookletCover', 'bookletPage',
];

void main() {
  test('十态里 plain 与 isPlaceholder 逐节点等价', () {
    int plains = 0, total = 0;
    final List<String> bad = <String>[];
    for (final String state in states) {
      final File f = File('app/data/states/$state.json');
      if (!f.existsSync()) continue;
      final Map<String, Object?> doc =
          jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      for (final Object? raw in (doc['nodes'] as List<Object?>)) {
        if (raw is! Map<String, Object?>) continue;
        final Object? imgRaw = raw['img'];
        if (imgRaw is! Map<String, Object?>) continue;
        total++;
        final bool plain = imgRaw['plain'] == true;
        final Node n = Node.fromJson(raw);
        final bool placeholder = n.img?.isPlaceholder ?? true;
        if (plain) plains++;
        if (plain != placeholder) {
          bad.add('$state ${raw['path']}: plain=$plain '
              'isPlaceholder=$placeholder (src=${imgRaw['src']}, '
              'sprite=${imgRaw['sprite']}, file=${imgRaw['file']})');
        }
      }
    }
    expect(total, greaterThan(0), reason: '一个带 img 的节点都没读到');
    expect(plains, greaterThan(0), reason: '没有 plain 节点，等价性无从验证');
    expect(bad, isEmpty, reason: 'plain 与 isPlaceholder 不等价：\n${bad.take(5).join('\n')}');
  });
}
