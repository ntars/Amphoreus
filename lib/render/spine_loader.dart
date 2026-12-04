// spine_loader —— M2 素材层 Spine 骨骼动画加载器（T-M2-05）。
//
// 从 `app/data/spine.json` 加载骨骼动画数据，提供查询接口。
// 注意：这是数据模型层，不包含 Spine 运行时渲染（需要官方 SDK）。

import 'dart:convert';
import 'package:flutter/services.dart';

import 'package:flutter/foundation.dart';

class SpineSkeleton {
  final String key; // PathID 作为唯一标识
  final String version; // Spine 版本（4.1.24）
  final List<int> hash; // [int, int] 哈希对
  final double x, y, width, height; // 边界框
  final List<String> animations; // 该骨骼包含的动画名列表

  SpineSkeleton({
    required this.key,
    required this.version,
    required this.hash,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.animations,
  });

  factory SpineSkeleton.fromJson(Map<String, dynamic> json, String key) {
    final Map<String, dynamic>? anims = json['animations'] as Map<String, dynamic>?;
    final List<String> animNames = anims != null ? List<String>.from(anims.keys) : <String>[];
    return SpineSkeleton(
      key: key,
      version: json['version'] as String? ?? '4.1.24',
      hash: List<int>.from(json['hash'] as List),
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 0,
      height: (json['height'] as num?)?.toDouble() ?? 0,
      animations: animNames,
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

class SpineAnimation {
  final String name; // 动画名（如 'FadeIn'）
  final double duration; // 持续时间

  SpineAnimation({required this.name, required this.duration});

  factory SpineAnimation.fromJson(Map<String, dynamic> json) {
    return SpineAnimation(
      name: json['name'] as String,
      duration: (json['duration'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'duration': duration,
      };
}

class SpineLoader {
  static const String _spineDataPath = 'app/data/spine.json';

  /// 读取 spine 数据：只走资源束。
  ///
  /// 这里早先用 `dart:io` 读本地文件，PWA 里会直接抛
  /// `Unsupported operation: _Namespace`，整个状态加载失败（线上实测：
  /// `load-fail=entrance err=Unsupported operation: _Namespace`）。
  static Future<Map<String, dynamic>?> _readSpineData() async {
    try {
      final String raw = await rootBundle.loadString(_spineDataPath);
      return (JsonDecoder().convert(raw) as Map).cast<String, dynamic>();
    } catch (e) {
      debugPrint('[AMPHOREUS] Spine 数据缺失（跳过骨骼动画加载）：$_spineDataPath — $e');
      return null;
    }
  }

  /// 加载所有骨骼动画数据。缺失时返回空 Map（不抛异常）。
  static Future<Map<String, SpineSkeleton>> loadAll() async {
    final Map<String, dynamic>? spineData = await _readSpineData();
    if (spineData == null) return <String, SpineSkeleton>{};

    final Map<String, dynamic> skeletons = spineData['skeletons'] as Map<String, dynamic>? ?? {};

    final Map<String, SpineSkeleton> result = {};
    for (final String key in skeletons.keys) {
      final Map<String, dynamic> skeletonJson = skeletons[key] as Map<String, dynamic>;
      result[key] = SpineSkeleton.fromJson(skeletonJson, key);

      debugPrint('[AMPHOREUS] 加载骨骼: $key (version=${skeletonJson['version']}, animations=${result[key]!.animations})');
    }

    debugPrint('[AMPHOREUS] 成功加载 ${result.length} 个骨骼');
    return result;
  }

  /// 获取指定骨骼的所有动画。
  static Future<List<SpineAnimation>> getAnimations(String skeletonKey) async {
    final Map<String, dynamic>? spineData = await _readSpineData();
    if (spineData == null) return <SpineAnimation>[];

    final Map<String, dynamic> skeletons = spineData['skeletons'] as Map<String, dynamic>? ?? {};
    final Map<String, dynamic>? skeleton = skeletons[skeletonKey];
    if (skeleton == null) return <SpineAnimation>[];

    final Map<String, dynamic> animations = skeleton['animations'] as Map<String, dynamic>? ?? {};
    final List<SpineAnimation> result = <SpineAnimation>[
      for (final MapEntry<String, dynamic> entry in animations.entries)
        SpineAnimation.fromJson({
          'name': entry.key,
          'duration': entry.value['duration'] ?? 0,
        }),
    ];

    return result;
  }

  /// 加载指定骨骼动画（通过 PathID）。
  static Future<SpineSkeleton?> loadSkeleton(String skeletonKey) async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all[skeletonKey];
  }

  /// 检查指定骨骼是否存在。
  static Future<bool> hasSkeleton(String skeletonKey) async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all.containsKey(skeletonKey);
  }

  /// 获取骨骼数量。
  static Future<int> countSkeletons() async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all.length;
  }

  /// 获取所有骨骼 key（去重）。
  static Future<Set<String>> skeletonKeys() async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return all.keys.toSet();
  }

  /// 按 version 分组。
  static Future<Map<String, List<SpineSkeleton>>> groupByVersion() async {
    final Map<String, SpineSkeleton> all = await loadAll();
    final out = <String, List<SpineSkeleton>>{};
    for (final entry in all.entries) {
      (out[entry.value.version] ??= <SpineSkeleton>[]).add(entry.value);
    }
    return out;
  }

  /// 获取所有唯一的 version。
  static Future<Set<String>> uniqueVersions() async {
    final Map<String, SpineSkeleton> all = await loadAll();
    return {for (final s in all.values) s.version};
  }

  /// 获取所有骨骼的动画统计。
  static Future<Map<String, List<String>>> getAllAnimations() async {
    final Map<String, SpineSkeleton> all = await loadAll();
    final Map<String, List<String>> result = <String, List<String>>{};

    for (final String key in all.keys) {
      final List<SpineAnimation> animations = await getAnimations(key);
      result[key] = animations.map((SpineAnimation a) => a.name).toList(growable: false);
    }

    return result;
  }

  /// 获取原始 spine.json 数据（供 stage.dart 使用）。
  static Future<Map<String, dynamic>> loadRawData() async =>
      await _readSpineData() ?? const <String, dynamic>{};
}
