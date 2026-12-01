import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/data/titan.dart';
import 'package:flutter_test/flutter_test.dart';

/// T-M1-08 验收：`assets/data/titans.json` 九条齐全（`01_Ianos` … `09_Moneta`），
/// 贴图名逐条可回指 sqlite，配色按实测口径记录（只有 01_Ianos 解出）。
void main() {
  late TitanTable table;

  setUpAll(() {
    final file = File('assets/data/titans.json');
    expect(file.existsSync(), isTrue,
        reason: 'assets/data/titans.json 不存在，先跑 tool/export_titans.py');
    table = TitanTable.fromJson(
      (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>(),
    );
  });

  test('九条齐全，编号 01..09 与名字严格对应', () {
    expect(table.schema, 1);
    expect(table.total, 9);
    expect(table.titans.length, 9);

    const expected = <String, String>{
      '01': 'Ianos',
      '02': 'Talentum',
      '03': 'Olonyx',
      '04': 'Georia',
      '05': 'Phageina',
      '06': 'Aigle',
      '07': 'Kephale',
      '08': 'Cerces',
      '09': 'Moneta',
    };
    expect({for (final t in table.titans) t.no: t.id}, expected);
    expect(table.titans.map((t) => t.no).toList(), expected.keys.toList());
  });

  test('sprite/texture/container 三条命名互相对应', () {
    for (final t in table.titans) {
      expect(t.sprite, '${t.no}_${t.id}');
      expect(t.texture.toLowerCase(), t.sprite.toLowerCase());
      expect(
        t.container,
        'assets/asbres/spriteoutput/tarotbooktitanicon/${t.texture.toLowerCase()}.png',
      );
      expect(t.block, endsWith('.block'));
      expect(t.pathId, isNot(0));
      expect(t.offset, greaterThan(0));
      expect(t.hash.length, inInclusiveRange(13, 16));
    }
  });

  test('RogueTitanType 枚举与 dump.cs 逐一对应，Georia 无枚举值', () {
    expect(table.byId('Ianos')!.rogueTitanType, 121);
    expect(table.byId('Phageina')!.rogueTitanType, 122);
    expect(table.byId('Aigle')!.rogueTitanType, 126);
    expect(table.byId('Cerces')!.rogueTitanType, 127);
    expect(table.byId('Kephale')!.rogueTitanType, 128);
    expect(table.byId('Olonyx')!.rogueTitanType, 129);
    expect(table.byId('Talentum')!.rogueTitanType, 130);
    expect(table.byId('Moneta')!.rogueTitanType, 120);
    expect(table.byId('Georia')!.rogueTitanType, isNull);
  });

  test('配色：只有 01_Ianos 解出，且值来自 bookletCover 实测', () {
    expect(table.colorResolved, 1);
    expect(table.withColor.map((t) => t.id).toList(), ['Ianos']);

    final ianos = table.byId('Ianos')!.color!;
    expect(ianos.hex, '#5a4b3a');
    expect(ianos.rgba.length, 4);
    expect(ianos.rgba[0], closeTo(0.3529, 0.0001));
    expect(ianos.rgba[1], closeTo(0.2941, 0.0001));
    expect(ianos.rgba[2], closeTo(0.2275, 0.0001));
    expect(ianos.rgba[3], 1.0);
    expect(ianos.source, contains('bookletCover.json'));

    for (final t in table.titans.where((t) => t.id != 'Ianos')) {
      expect(t.colorResolved, isFalse, reason: '${t.id} 不该有配色');
      expect(t.color, isNull);
    }
  });

  test('colorBlocker 写清缺什么，不是占位符', () {
    expect(table.colorBlocker, contains('白色单色蒙版'));
    expect(table.colorBlocker, contains('m_Color'));
    expect(table.colorBlocker.length, greaterThan(30));
  });

  test('hexByTitan 只导出已解出的条目', () {
    expect(table.hexByTitan, {'Ianos': '#5a4b3a'});
  });
}