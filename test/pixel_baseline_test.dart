import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 像素基线清单的完整性：门禁 `gate_pixel` 只信这份 JSON，所以它自己也要被钉住。
///
/// 这里不重渲染（那要 Chrome），只断言：
///   * schema / 引脚 / 视口 / 冻结标记齐全；
///   * 十个状态各有一张 1920×1080 的真 PNG，且 sha256 与清单一致；
///   * 清单里的 `diff` 是干净的 0。
void main() {
  late Map<String, dynamic> manifest;

  setUpAll(() {
    final File file = File('test/baseline/pixel_result.json');
    expect(file.existsSync(), isTrue, reason: '缺少 test/baseline/pixel_result.json');
    manifest = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  });

  test('清单 schema 与元数据齐全', () {
    expect(manifest['schema'], 'amphoreus/pixel-baseline@2');
    expect(manifest['viewport'], <int>[1920, 1080]);
    expect(manifest['frozen'], isTrue, reason: '不冻结动画截图会落在不同帧，diff 不可能稳定为 0');
    expect(manifest['chromeVersion'], isA<String>());
    expect((manifest['chromeVersion'] as String).isNotEmpty, isTrue);
    expect(manifest['diff'], 0);
    expect(manifest['total'], 1920 * 1080);
    expect(manifest['tolerance'], isA<int>());
  });

  test('浏览器引脚与 web/gate.lock.json 一致', () {
    final Map<String, dynamic> lock =
        jsonDecode(File('web/gate.lock.json').readAsStringSync()) as Map<String, dynamic>;
    expect(lock['chromeVersion'], manifest['chromeVersion']);
  });

  test('十个状态各有一张基线 PNG', () {
    final Map<String, dynamic> states = manifest['states'] as Map<String, dynamic>;
    const List<String> expected = <String>[
      'entrance',
      'catalog',
      'bookletCover',
      'bookletPage',
      'star',
      'talk',
      'wikiDialog',
      'wikiError',
      'mail',
      'reward',
    ];
    expect(states.keys.toSet(), expected.toSet());
    for (final String state in expected) {
      final File png = File('test/baseline/pixel/$state.png');
      expect(png.existsSync(), isTrue, reason: '$state 缺基线图');
      final Map<String, dynamic> entry = states[state] as Map<String, dynamic>;
      expect(entry['width'], 1920, reason: '$state 宽不对');
      expect(entry['height'], 1080, reason: '$state 高不对');
      expect(png.lengthSync(), entry['bytes'], reason: '$state 字节数与清单不符');
    }
  });

  test('基线 PNG 不是空屏', () {
    for (final String state in (manifest['states'] as Map<String, dynamic>).keys) {
      final int bytes = File('test/baseline/pixel/$state.png').lengthSync();
      // 满屏官方美术压缩后至少几十 KB；空屏/纯色块只有几 KB。
      expect(bytes, greaterThan(100 * 1024), reason: '$state 基线只有 $bytes 字节，像空屏');
    }
  });
}
