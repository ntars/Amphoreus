import 'dart:convert';

import 'package:amphoreus/game/star_collector.dart';
import 'package:flutter_test/flutter_test.dart';

/// 星图收集系统测试（手册 T-M4-03）。
void main() {
  /// 创建测试用的星星数据。
  List<StarData> createTestStars() {
    return <StarData>[
      StarData(
        id: 'star_01',
        pathId: 1,
        position: [100.0, 200.0],
        collected: false,
        spriteName: 'star_icon_01',
      ),
      StarData(
        id: 'star_02',
        pathId: 2,
        position: [300.0, 400.0],
        collected: false,
        spriteName: 'star_icon_02',
      ),
      StarData(
        id: 'star_03',
        pathId: 3,
        position: [500.0, 600.0],
        collected: false,
        spriteName: 'star_icon_03',
      ),
    ];
  }

  test('StarCollector 初始状态正确', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    expect(collector.totalCount, 3);
    expect(collector.collectedCount, 0);
    expect(collector.progress, 0.0);
    expect(collector.isComplete, false);
    expect(collector.uncollectedStars.length, 3);
    expect(collector.collectedStars.isEmpty, true);
  });

  test('collectStar 正确收集星星', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    // 收集第一颗
    final bool collected1 = collector.collectStar('star_01');
    expect(collected1, isTrue);
    expect(collector.collectedCount, 1);
    expect(collector.progress, closeTo(1.0 / 3.0, 1e-6));

    // 收集第二颗
    final bool collected2 = collector.collectStar('star_02');
    expect(collected2, isTrue);
    expect(collector.collectedCount, 2);

    // 收集第三颗（完成）
    final bool collected3 = collector.collectStar('star_03');
    expect(collected3, isTrue);
    expect(collector.isComplete, true);
    expect(collector.collectedCount, 3);
  });

  test('collectStar 对已收集的星星返回 false', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    // 收集第一颗
    expect(collector.collectStar('star_01'), isTrue);

    // 再次收集同一颗，应返回 false
    expect(collector.collectStar('star_01'), isFalse);
    expect(collector.collectedCount, 1); // 计数不变
  });

  test('collectStar 对未知 ID 抛出异常', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    expect(
      () => collector.collectStar('unknown_star'),
      throwsA(isA<StateError>()),
    );
  });

  test('uncollectStar 正确取消收集', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    // 先收集
    collector.collectStar('star_01');
    expect(collector.collectedCount, 1);

    // 取消收集
    collector.uncollectStar('star_01');
    expect(collector.collectedCount, 0);
  });

  test('uncollectStar 对未知 ID 抛出异常', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    expect(
      () => collector.uncollectStar('unknown_star'),
      throwsA(isA<StateError>()),
    );
  });

  test('sortedByPosition 按 Y 优先 X 排序', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    final List<StarData> sorted = collector.sortedByPosition;
    expect(sorted[0].id, 'star_01'); // [100, 200]
    expect(sorted[1].id, 'star_02'); // [300, 400]
    expect(sorted[2].id, 'star_03'); // [500, 600]
  });

  test('getPositionDistribution 统计位置分布', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    final Map<String, int> distribution = collector.getPositionDistribution();
    expect(distribution.length, 3); // 3 个不同位置
    for (final int count in distribution.values) {
      expect(count, 1); // 每个位置只有 1 颗星星
    }
  });

  test('serialize / deserialize 存档恢复', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    // 收集部分星星
    collector.collectStar('star_01');
    collector.collectStar('star_03');

    // 序列化
    final String encoded = collector.serialize();
    expect(encoded.isNotEmpty, true);

    // 创建新的收集器（模拟新会话）
    final StarCollector newCollector = StarCollector(stars: createTestStars());

    // 反序列化
    newCollector.deserialize(encoded);

    expect(newCollector.collectedCount, 2);
    expect(
      newCollector.stars.where((s) => s.collected).map((s) => s.id).toSet(),
      {'star_01', 'star_03'},
    );
  });

  test('serialize / deserialize 长度不匹配时抛出异常', () {
    // 手动构造错误长度的存档
    final String badEncoded = base64Encode(utf8.encode(jsonEncode(<bool>[true, false]))); // 只有 2 个元素

    final StarCollector newCollector = StarCollector(stars: createTestStars());

    expect(
      () => newCollector.deserialize(badEncoded),
      throwsA(isA<FormatException>()),
    );
  });

  test('resetAll 重置所有星星', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    // 收集所有
    for (final String id in ['star_01', 'star_02', 'star_03']) {
      collector.collectStar(id);
    }
    expect(collector.isComplete, true);

    // 重置
    collector.resetAll();
    expect(collector.collectedCount, 0);
    expect(collector.isComplete, false);
  });

  test('StarData.fromJson 解析正确', () {
    final Map<String, dynamic> json = <String, dynamic>{
      'id': 'star_test',
      'pathId': 42,
      'position': [100.0, 200.0],
      'collected': true,
      'spriteName': 'test_sprite',
    };

    final StarData star = StarData.fromJson(json);
    expect(star.id, 'star_test');
    expect(star.pathId, 42);
    expect(star.position, <double>[100.0, 200.0]);
    expect(star.collected, isTrue);
    expect(star.spriteName, 'test_sprite');
  });

  test('StarData.toJson 序列化正确', () {
    final StarData star = StarData(
      id: 'star_test',
      pathId: 42,
      position: [100.0, 200.0],
      collected: true,
      spriteName: 'test_sprite',
    );

    final Map<String, dynamic> json = star.toJson();
    expect(json['id'], 'star_test');
    expect(json['pathId'], 42);
    expect(json['position'], <double>[100.0, 200.0]);
    expect(json['collected'], isTrue);
  });

  test('StarCollector.toString 输出可读', () {
    final StarCollector collector = StarCollector(stars: createTestStars());
    final String str = collector.toString();

    expect(str.contains('StarCollector'), isTrue);
    expect(str.contains('total: 3'), isTrue);
    expect(str.contains('collected: 0'), isTrue);
    expect(str.contains('progress: 0.0%'), isTrue);
  });

  test('空星星列表的边界情况', () {
    final StarCollector collector = StarCollector(stars: const <StarData>[]);

    expect(collector.totalCount, 0);
    expect(collector.collectedCount, 0);
    expect(collector.progress, 0.0); // 空列表进度为 0（不是 NaN）
    expect(collector.isComplete, false); // 空列表不算完成
  });

  test('单颗星星的收集流程', () {
    final StarCollector collector = StarCollector(
      stars: <StarData>[
        StarData(id: 'only_star', pathId: 1, position: [0.0, 0.0], collected: false, spriteName: ''),
      ],
    );

    expect(collector.totalCount, 1);
    expect(collector.collectStar('only_star'), isTrue);
    expect(collector.isComplete, true);
  });

  test('大量星星的性能：100 颗', () {
    final List<StarData> stars = <StarData>[
      for (int i = 0; i < 100; i++)
        StarData(
          id: 'star_$i',
          pathId: i,
          position: [i.toDouble(), (i * 2).toDouble()],
          collected: false,
          spriteName: 'star_$i',
        ),
    ];

    final StarCollector collector = StarCollector(stars: stars);

    // 收集所有
    for (int i = 0; i < 100; i++) {
      collector.collectStar('star_$i');
    }

    expect(collector.isComplete, true);
    expect(collector.collectedCount, 100);
    expect(collector.progress, closeTo(1.0, 1e-6));
  });

  test('StarData.toString 输出可读', () {
    final StarData star = StarData(
      id: 'star_test',
      pathId: 1,
      position: [0.0, 0.0],
      collected: true,
      spriteName: 'test',
    );

    final String str = star.toString();
    expect(str.contains('StarData'), isTrue);
    expect(str.contains('star_test'), isTrue);
    expect(str.contains('collected=true'), isTrue);
  });

  test('StarCollector.groupByPosition 按位置分组', () {
    final List<StarData> stars = <StarData>[
      StarData(id: 'a', pathId: 1, position: [100.0, 200.0], collected: false, spriteName: ''),
      StarData(id: 'b', pathId: 2, position: [100.0, 200.0], collected: false, spriteName: ''), // 同位置
      StarData(id: 'c', pathId: 3, position: [300.0, 400.0], collected: false, spriteName: ''),
    ];

    final StarCollector collector = StarCollector(stars: stars);
    final Map<String, int> distribution = collector.getPositionDistribution();

    // 2 个不同位置
    expect(distribution.length, 2);
    // [100, 200] 位置有 2 颗星星
    expect(distribution['100,200'], 2);
    // [300, 400] 位置有 1 颗星星
    expect(distribution['300,400'], 1);
  });

  test('StarCollector.whereGrade 过滤（通过 collected 状态）', () {
    final StarCollector collector = StarCollector(stars: createTestStars());

    // 收集部分
    collector.collectStar('star_01');

    final List<StarData> collected = collector.collectedStars;
    expect(collected.length, 1);
    expect(collected[0].id, 'star_01');

    final List<StarData> uncollected = collector.uncollectedStars;
    expect(uncollected.length, 2);
  });

  test('StarCollector.serialize / deserialize 空列表', () {
    final StarCollector collector = StarCollector(stars: const <StarData>[]);

    // 空列表序列化
    final String encoded = collector.serialize();
    expect(encoded.isNotEmpty, true);

    // 空列表反序列化
    final StarCollector newCollector = StarCollector(stars: const <StarData>[]);
    newCollector.deserialize(encoded);

    expect(newCollector.collectedCount, 0);
  });
}
