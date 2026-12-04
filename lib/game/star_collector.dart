// star_collector —— M4 交互层星图收集系统（T-M4-03）。
//
// 管理 `star` 状态下的星星收集逻辑，包括：
// - 已收集/未收集状态追踪
// - 收集进度计算
// - 收集事件触发

import 'dart:convert';

/// 单颗星星的数据。
class StarData {
  StarData({
    required this.id,
    required this.pathId,
    required this.position,
    required this.collected,
    required this.spriteName,
  });

  final String id;
  final int pathId;
  final List<double> position; // [x, y]
  bool collected;
  final String spriteName;

  factory StarData.fromJson(Map<String, dynamic> json) {
    return StarData(
      id: json['id'] as String,
      pathId: json['pathId'] as int,
      position: (json['position'] as List<dynamic>).cast<double>(),
      collected: json['collected'] is bool ? (json['collected'] as bool) : false,
      spriteName: json['spriteName'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'pathId': pathId,
        'position': position,
        'collected': collected,
        'spriteName': spriteName,
      };

  @override
  String toString() => 'StarData($id, collected=$collected)';
}

/// 星图收集器。
class StarCollector {
  StarCollector({required this.stars});

  final List<StarData> stars;

  /// 已收集星星数量。
  int get collectedCount => stars.where((s) => s.collected).length;

  /// 总星星数量。
  int get totalCount => stars.length;

  /// 收集进度（0.0 → 1.0）。
  double get progress => totalCount == 0 ? 0.0 : collectedCount / totalCount;

  /// 判断是否全部收集完成。
  bool get isComplete => collectedCount == totalCount && totalCount > 0;

  /// 收集指定星星。
  bool collectStar(String starId) {
    final StarData target = stars.firstWhere(
      (s) => s.id == starId,
      orElse: () => throw StateError('未知星星 ID: $starId'),
    );

    if (target.collected) return false; // 已收集，跳过

    target.collected = true;
    return true;
  }

  /// 取消收集指定星星。
  void uncollectStar(String starId) {
    final StarData target = stars.firstWhere(
      (s) => s.id == starId,
      orElse: () => throw StateError('未知星星 ID: $starId'),
    );

    target.collected = false;
  }

  /// 获取未收集的星星列表。
  List<StarData> get uncollectedStars => stars.where((s) => !s.collected).toList();

  /// 获取已收集的星星列表。
  List<StarData> get collectedStars => stars.where((s) => s.collected).toList();

  /// 按位置排序（Y 优先，X 次之）。
  List<StarData> get sortedByPosition => List<StarData>.from(stars)
    ..sort((a, b) => a.position[1].compareTo(b.position[1]) != 0
        ? a.position[1].compareTo(b.position[1])
        : a.position[0].compareTo(b.position[0]));

  /// 获取星星位置分布统计。
  Map<String, int> getPositionDistribution() {
    final Map<String, int> distribution = {};
    for (final StarData star in stars) {
      final String key = '${star.position[0].toStringAsFixed(0)},${star.position[1].toStringAsFixed(0)}';
      distribution[key] = (distribution[key] ?? 0) + 1;
    }
    return distribution;
  }

  /// 序列化收集状态（用于存档）。
  String serialize() {
    final List<bool> collectedFlags = stars.map((s) => s.collected).toList();
    return base64Encode(utf8.encode(jsonEncode(collectedFlags)));
  }

  /// 从存档恢复收集状态。
  void deserialize(String encoded) {
    try {
      final String decoded = utf8.decode(base64Decode(encoded));
      final List<bool> collectedFlags = List<bool>.from(jsonDecode(decoded) as List);

      if (collectedFlags.length != stars.length) {
        throw FormatException('存档数据长度不匹配');
      }

      for (var i = 0; i < stars.length; i++) {
        stars[i].collected = collectedFlags[i];
      }
    } catch (e) {
      throw FormatException('存档数据解析失败: $e');
    }
  }

  /// 重置所有星星为未收集状态。
  void resetAll() {
    for (final StarData star in stars) {
      star.collected = false;
    }
  }

  @override
  String toString() => 'StarCollector(total: $totalCount, collected: $collectedCount, progress: ${(progress * 100).toStringAsFixed(1)}%)';
}
