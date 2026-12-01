import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/data/asset_index.dart';
import 'package:flutter_test/flutter_test.dart';

/// T-M1-07 验收：`assets/data/asset_index.json` 必须与
/// `hsr_all_assets.sqlite3` 的 `container_l LIKE '%tarotbook%'` 子集逐条一致。
///
/// 数字来源（sqlite 实测，非估计）：
///   SELECT count(*) FROM assets WHERE container_l LIKE '%tarotbook%'  -> 10407
///   group by type -> MonoBehaviour 8106 / Sprite 787 / Texture2D 704 /
///                    AnimationClip 371 / Material 281 / Animator 139 /
///                    Mesh 11 / Shader 8
///   count(distinct source_file) -> 83
void main() {
  late AssetIndex index;

  setUpAll(() {
    final file = File('assets/data/asset_index.json');
    expect(file.existsSync(), isTrue,
        reason: 'assets/data/asset_index.json 不存在，先跑 tool/export_asset_index.py');
    final raw = jsonDecode(file.readAsStringSync());
    index = AssetIndex.fromJson((raw as Map).cast<String, Object?>());
  });

  test('文档头与条数与 sqlite 对账', () {
    expect(index.schema, 1);
    expect(index.generatedFrom, 'hsr_all_assets.sqlite3');
    expect(index.where, contains('tarotbook'));
    expect(index.total, 10407);
    expect(index.assets.length, 10407);
  });

  test('byType 八类齐全且合计等于 total', () {
    const expected = <String, int>{
      'MonoBehaviour': 8106,
      'Sprite': 787,
      'Texture2D': 704,
      'AnimationClip': 371,
      'Material': 281,
      'Animator': 139,
      'Mesh': 11,
      'Shader': 8,
    };
    expect(index.byType, expected);
    expect(
      index.byType.values.fold<int>(0, (a, b) => a + b),
      index.total,
    );
  });

  test('每条记录字段自洽：容器/来源/类型/id 唯一', () {
    final ids = <int>{};
    for (final a in index.assets) {
      expect(a.id, greaterThan(0));
      expect(ids.add(a.id), isTrue, reason: 'id ${a.id} 重复');
      expect(a.name.isNotEmpty, isTrue);
      expect(a.container, contains('tarotbook'));
      expect(a.block, endsWith('.block'));
      expect(a.offset, greaterThanOrEqualTo(0));
      expect(a.hash.length, inInclusiveRange(13, 16),
          reason: '${a.container} hash=${a.hash}');
      expect(
        const {'prefab', 'png', 'mat', 'anim', 'spriteatlas', 'asset',
            'controller', 'fbx', 'tga', 'jpg'},
        contains(a.ext),
      );
    }
    expect(ids.length, 10407);
  });

  test('prefab 容器 128 个、记录 8210 条，与 legacy 目录口径可对账', () {
    final containers = index.prefabContainers;
    expect(containers.length, 128);
    expect(index.prefabs.length, 8210);

    // UI prefab 分布：widget 57 / booklet 26 / 根 24 / card 14 = 121。
    // legacy README 记 124（58/26/26/14），差 3 是因为索引只覆盖打进这 83 个
    // block 的 prefab，而 legacy 是对 assets/asbres/ui/tarotbook/ 目录全量扫描。
    int countIn(String dirSuffix) => containers
        .where((c) => c.contains('ui/tarotbook/$dirSuffix/'))
        .length;
    expect(countIn('widget'), 57);
    expect(countIn('booklet'), 26);
    expect(countIn('card'), 14);
    final rootLevel = containers.where((c) {
      final rest = c.split('ui/tarotbook/').last;
      return rest.split('/').length == 1 && rest.endsWith('.prefab');
    }).length;
    expect(rootLevel, 24);
    expect(countIn('widget') + countIn('booklet') + countIn('card') + rootLevel,
        121);
  });

  test('已知键可直接命中：tarotbookiconwait.png 与 Material 281 条', () {
    final hit = index.byContainer(
      'assets/asbres/spriteoutput/ui/tarotbook/tarotbookiconwait.png',
    );
    expect(hit, isNotNull);
    expect(hit!.name.toLowerCase(), 'tarotbookiconwait');
    expect(hit.type, 'Sprite');
    expect(hit.block, endsWith('.block'));

    expect(index.ofType('Material').length, 281);
    expect(index.ofType('Texture2D').length, 704);
    expect(index.ofType('Sprite').length, 787);
    expect(index.ofType('AnimationClip').length, 371);
  });

  test('来源 bundle 83 个，PathID 覆盖 i64 正负两端', () {
    expect(index.blocks.length, 83);
    final pathIds = index.assets.map((a) => a.pathId);
    expect(pathIds.reduce((a, b) => a < b ? a : b), lessThan(0));
    expect(pathIds.reduce((a, b) => a > b ? a : b), greaterThan(0));
  });

  test('groupByContainer 覆盖 1285 个容器且不丢条', () {
    final grouped = index.groupByContainer();
    expect(grouped.length, 1285);
    expect(
      grouped.values.fold<int>(0, (a, b) => a + b.length),
      index.total,
    );
  });
}
