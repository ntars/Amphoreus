// about 页数据完整性（R-AMP-13 应用内「关于」页）。
//
// 验证 app/data/about.json 存在、六项事实齐全、许可声明三条、
// 指向 NOTICE、且 pubspec 声明了该资源（否则 rootBundle 取不到）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> about;
  late String pubspec;

  setUpAll(() {
    about = jsonDecode(File('app/data/about.json').readAsStringSync())
        as Map<String, dynamic>;
    pubspec = File('pubspec.yaml').readAsStringSync();
  });

  test('about.json 已声明在 pubspec assets（rootBundle 可读）', () {
    expect(pubspec.contains('app/data/about.json'), isTrue);
  });

  test('六项事实齐全且非空', () {
    final List<String> facts =
        (about['facts'] as List<dynamic>).cast<String>();
    expect(facts.length, 6);
    for (final String f in facts) {
      expect(f.trim().isNotEmpty, isTrue);
    }
  });

  test('六项事实逐项可识别（与 README/NOTICE 同义的六个锚点）', () {
    final String joined = (about['facts'] as List<dynamic>).cast<String>().join('\n');
    expect(RegExp(r'非官方').hasMatch(joined), isTrue, reason: '非官方');
    expect(RegExp(r'研究').hasMatch(joined), isTrue, reason: '研究性复刻');
    expect(RegExp(r'商业').hasMatch(joined), isTrue, reason: '不用于商业');
    expect(RegExp(r'无.{0,4}隶属|无赞助|无背书').hasMatch(joined), isTrue,
        reason: '无隶属/赞助/背书');
    expect(RegExp(r'素材.{0,12}米哈游|米哈游.{0,6}所有').hasMatch(joined), isTrue,
        reason: '素材版权归米哈游');
    expect(RegExp(r'RPG_CN\.ttf').hasMatch(joined), isTrue, reason: '字体边界');
    expect(RegExp(r'不属于?\s?MIT').hasMatch(joined), isTrue, reason: '不属于 MIT');
  });

  test('许可声明三条且指向 THIRD-PARTY.md / LICENSE', () {
    final List<dynamic> licenses = about['licenses'] as List<dynamic>;
    expect(licenses.length, 4);
    final Set<String> files = <String>{};
    for (final dynamic row in licenses) {
      final Map<String, dynamic> m = row as Map<String, dynamic>;
      expect((m['layer'] as String).isNotEmpty, isTrue);
      expect((m['license'] as String).isNotEmpty, isTrue);
      files.add(m['file'] as String);
    }
    expect(files, contains('NOTICE'));
    expect(files, contains('LICENSE'));
    expect(files, contains('THIRD-PARTY.md'));
  });

  test('指向 NOTICE 且声明仓库不含素材', () {
    expect(about['noticeLink'], 'NOTICE');
    expect(about['noAssetsInRepo'], isTrue);
  });
}
