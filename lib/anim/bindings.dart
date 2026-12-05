// bindings —— 官方 AnimationClip 与状态/节点的绑定表（`app/data/anim/bindings.json`）。
//
// 官方 clip 的曲线路径就是目标的 transform 路径（`Outside/PageInfo`、
// `Root/PanelContent/...`），状态 dump 用的是同一套路径，因此可以按路径后缀把
// clip 精确落到节点上。绑定表由 `tool/gen_anim_bindings.py` 生成，两级证据：
//
//   * `via: "paths"` —— 路径覆盖率实测（严格），clip 的每条非根路径都能在本态找到节点；
//   * `via: "name"`  —— 命名对照（较弱），路径覆盖不足但名字唯一指向某态时才用。
//
// 判定阈值与生成脚本一致，不要在两处各写一套。

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../dev/log.dart';

/// 绑定表：状态 → clip 名单 / 曲线路径 → clip 名单。
@immutable
class AnimBindings {
  const AnimBindings({
    required this.stateClips,
    required this.statePathClips,
    required this.clipInfo,
    required this.totalClips,
  });

  /// 状态名 → 该状态拥有的 clip 名（按生成顺序）。
  final Map<String, List<String>> stateClips;

  /// 状态名 → 曲线路径 → clip 名（路径是相对 animator 根的路径）。
  final Map<String, Map<String, List<String>>> statePathClips;

  /// clip 名 → 判定信息（verdict / via / state / coverage）。
  final Map<String, Map<String, dynamic>> clipInfo;

  final int totalClips;

  static const AnimBindings empty = AnimBindings(
    stateClips: <String, List<String>>{},
    statePathClips: <String, Map<String, List<String>>>{},
    clipInfo: <String, Map<String, dynamic>>{},
    totalClips: 0,
  );

  static const String assetKey = 'app/data/anim/bindings.json';

  /// 从资源束读取；缺失时返回 [empty]（渲染退回静态姿态，不崩）。
  static Future<AnimBindings> load() async {
    try {
      final String raw = await rootBundle.loadString(assetKey);
      return fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (e) {
      appLog('[AMPHOREUS] bindings 加载失败：$e');
      return empty;
    }
  }

  static AnimBindings fromJson(Map<String, dynamic> json) {
    final Map<String, List<String>> clips = <String, List<String>>{};
    final Map<String, Map<String, List<String>>> paths =
        <String, Map<String, List<String>>>{};

    final Map<String, dynamic> states =
        (json['states'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    for (final MapEntry<String, dynamic> entry in states.entries) {
      final Map<String, dynamic> body = (entry.value as Map).cast<String, dynamic>();
      clips[entry.key] = <String>[
        for (final dynamic c in (body['clips'] as List<dynamic>?) ?? const <dynamic>[])
          if (c is String) c,
      ];
      final Map<String, List<String>> byPath = <String, List<String>>{};
      final Map<String, dynamic> rawPaths =
          (body['paths'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      for (final MapEntry<String, dynamic> p in rawPaths.entries) {
        byPath[p.key] = <String>[
          for (final dynamic c in (p.value as List<dynamic>?) ?? const <dynamic>[])
            if (c is String) c,
        ];
      }
      paths[entry.key] = byPath;
    }

    final Map<String, Map<String, dynamic>> info = <String, Map<String, dynamic>>{};
    final Map<String, dynamic> rawInfo =
        (json['clips'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    for (final MapEntry<String, dynamic> entry in rawInfo.entries) {
      if (entry.value is Map<String, dynamic>) {
        info[entry.key] = (entry.value as Map<String, dynamic>);
      }
    }

    return AnimBindings(
      stateClips: clips,
      statePathClips: paths,
      clipInfo: info,
      totalClips: (json['totalClips'] as num?)?.toInt() ?? info.length,
    );
  }

  /// 该状态在进入时要播的 clip：优先 FadeIn，其次第一个非 Loop 的 clip。
  String? entranceClip(String state) {
    final List<String> names = stateClips[state] ?? const <String>[];
    if (names.isEmpty) return null;
    for (final String n in names) {
      if (n.contains('FadeIn') && !n.contains('Loop')) return n;
    }
    for (final String n in names) {
      if (!n.contains('Loop')) return n;
    }
    return names.first;
  }

  /// 该状态在离开时要播的 clip（FadeOut），没有则返回 null。
  String? exitClip(String state) {
    final List<String> names = stateClips[state] ?? const <String>[];
    for (final String n in names) {
      if (n.contains('FadeOut')) return n;
    }
    return null;
  }

  /// 循环类 clip（持续呼吸/闪光效果），进入状态后常驻播放。
  List<String> loopClips(String state) => <String>[
        for (final String n in stateClips[state] ?? const <String>[])
          if (n.contains('Loop')) n,
      ];

  /// 本态所有「路径 → clip」绑定。
  Map<String, List<String>> pathClips(String state) =>
      statePathClips[state] ?? const <String, List<String>>{};

  /// 该状态是否由实测（而非命名对照）得到。
  bool isMeasured(String clip) => (clipInfo[clip]?['via'] as String?) == 'paths';
}
