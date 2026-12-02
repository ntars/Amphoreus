/// spine_loader —— M2 素材层 Spine 骨骼动画加载器（T-M2-05）。
///
/// 从 `app/data/spine.json` 读取骨骼动画数据，生成 Flutter Spine 运行时可用的格式。
/// 支持 Spine 4.1.24 子集（本项目使用的版本）。
///
/// 使用方式：`await SpineLoader.loadSkeleton(skeletonKey)`

import 'dart:convert';
import 'dart:io';

class SpineSkeleton {
  final String key; // PathID 作为唯一标识
  final String version; // Spine 版本（4.1.24）
  final List<int> hash; // [int, int] 哈希对
  final double x, y, width, height; // 边界框

  SpineSkeleton({
    required this.key,
    required this.version,
    required this.hash,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  factory SpineSkeleton.fromJson(Map<String, dynamic> json, String key) {
    return SpineSkeleton(
      key: key,
      version: json['version'] as String? ?? '4.1.24',
      hash: List<int>.from(json['hash'] as List),
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 0,
      height: (json['height'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'key': key,
      'version': version,
      'hash': hash,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
    };
  }
}

class SpineLoader {
  static const String _spineDataPath = 'app/data/spine.json';

  /// 加载所有骨骼动画数据
  static Future<Map<String, SpineSkeleton>> loadAll() async {
    final File spineFile = File(_spineDataPath);
    if (!spineFile.existsSync()) {
      throw StateError('M2 素材缺失：app/data/spine.json');
    }

    final Map<String, dynamic> spineData =
        (JsonDecoder().convert(spineFile.readAsStringSync()) as Map).cast<String, dynamic>();

    final Map<String, dynamic> skeletons = spineData['skeletons'] as Map<String, dynamic>? ?? {};

    final Map<String, SpineSkeleton> result = {};
    for (final String key in skeletons.keys) {
      final Map<String, dynamic> skeletonJson = skeletons[key] as Map<String, dynamic>;
      result[key] = SpineSkeleton.fromJson(skeletonJson, key);
    }

    return result;
  }

  /// 加载指定骨骼动画（通过 PathID）
  static Future<SpineSkeleton?> loadSkeleton(String skeletonKey) async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all[skeletonKey];
  }

  /// 检查指定骨骼是否存在
  static Future<bool> hasSkeleton(String skeletonKey) async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all.containsKey(skeletonKey);
  }

  /// 获取骨骼数量
  static Future<int> countSkeletons() async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all.length;
  }
}
