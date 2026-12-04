import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/anim/clip.dart';
import 'package:flutter_test/flutter_test.dart';

/// 动画解析测试（手册 T-M1-04）：clip 目录与 `anim_clips.json` 逐条对账。
/// 规模随官方 clip 导入单调增长，断言只校验"目录/汇总/索引三者一致 + 不低于历史基线"。
void main() {
  final Directory root = Directory.current;
  final Directory clipDir = Directory('${root.path}/app/data/anim/clips');
  late final List<File> files = clipDir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.json') && !f.uri.pathSegments.last.startsWith('_'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
  late final List<AnimClip> clips = <AnimClip>[
    for (final File f in files)
      AnimClip.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>),
  ];

  test('clip 文件数与 anim_clips.json 一致（基线 83）', () {
    final List<dynamic> rows =
        jsonDecode(File('${root.path}/app/data/anim_clips.json').readAsStringSync()) as List<dynamic>;
    expect(files.length, greaterThanOrEqualTo(83));
    expect(clips.length, files.length);
    expect(rows.length, files.length);
  });

  test('曲线/关键帧总数不低于历史基线（802 / 1841）', () {
    final int curves = clips.fold<int>(0, (int sum, AnimClip c) => sum + c.curves.length);
    final int keyframes = clips.fold<int>(0, (int sum, AnimClip c) => sum + c.keyframeCount);
    expect(curves, greaterThanOrEqualTo(802));
    expect(keyframes, greaterThanOrEqualTo(1841));
    final List<dynamic> rows =
        jsonDecode(File('${root.path}/app/data/anim_clips.json').readAsStringSync()) as List<dynamic>;
    int rowCurves = 0;
    int rowKeys = 0;
    for (final dynamic raw in rows) {
      final Map<String, dynamic> row = raw as Map<String, dynamic>;
      rowCurves += (row['curves'] as num).toInt();
      rowKeys += (row['keyframes'] as num).toInt();
    }
    expect(rowCurves, curves, reason: 'anim_clips.json 曲线总数与 clip 文件不一致');
    expect(rowKeys, keyframes, reason: 'anim_clips.json 关键帧总数与 clip 文件不一致');
  });

  test('与 _index.json 的统计一致（索引不自证，逐条对账）', () {
    final File indexFile = File('${root.path}/app/data/anim/clips/_index.json');
    final Map<String, dynamic> index =
        jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
    expect(index['clips'], clips.length);
    final int curves = clips.fold<int>(0, (int sum, AnimClip c) => sum + c.curves.length);
    final int keyframes = clips.fold<int>(0, (int sum, AnimClip c) => sum + c.keyframeCount);
    expect(index['curves'], curves);
    expect(index['keyframes'], keyframes);

    final Map<String, int> curveCounts = <String, int>{
      for (final AnimClip c in clips) c.name: c.curves.length,
    };
    for (final dynamic raw in index['entries'] as List<dynamic>) {
      final Map<String, dynamic> entry = raw as Map<String, dynamic>;
      final String name = entry['name'] as String;
      expect(curveCounts[name], entry['curves'], reason: '$name 曲线数不一致');
      final AnimClip clip = clips.firstWhere((AnimClip c) => c.name == name);
      expect(clip.keyframeCount, entry['keyframes'], reason: '$name 关键帧数不一致');
      expect(clip.duration, closeTo((entry['duration'] as num).toDouble(), 1e-6),
          reason: '$name 时长不一致');
      expect(clip.loop, entry['loop'], reason: '$name 循环标记不一致');
    }
  });

  test('每条曲线的关键帧时间单调不减，且不超出 clip 时长', () {
    for (final AnimClip clip in clips) {
      for (final Curve curve in clip.curves) {
        expect(curve.keyframes, isNotEmpty,
            reason: '${clip.name}/${curve.path}/${curve.attribute} 无关键帧');
        double previous = -1;
        for (final Keyframe keyframe in curve.keyframes) {
          expect(keyframe.t, greaterThanOrEqualTo(previous),
              reason: '${clip.name}/${curve.attribute} 时间倒退');
          previous = keyframe.t;
        }
        expect(curve.lastT, lessThanOrEqualTo(clip.duration + 1e-4),
            reason: '${clip.name}/${curve.attribute} 末帧 ${curve.lastT} 超出 ${clip.duration}');
      }
    }
  });

  test('属性名收敛在已知集合内（未知属性要在 M5 显式归类）', () {
    final Set<String> known = <String>{
      'm_IsActive',
      'm_Alpha',
      'm_Color.a',
      'm_Color.r',
      'm_Color.g',
      'm_Color.b',
      'm_AnchoredPosition.x',
      'm_AnchoredPosition.y',
      'm_SizeDelta.x',
      'm_SizeDelta.y',
      'm_LocalScale.x',
      'm_LocalScale.y',
      'm_LocalRotation.z',
      'm_FillAmount',
      'm_Enabled',
      '_TargetAlpha',
      'm_AnchorMax.x',
      'm_AnchorMax.y',
      'm_AnchorMin.x',
      'm_AnchorMin.y',
      'm_Pivot.x',
      'm_Pivot.y',
    };
    final Map<String, int> unknown = <String, int>{};
    for (final AnimClip clip in clips) {
      for (final Curve curve in clip.curves) {
        if (!known.contains(curve.attribute) &&
            !curve.attribute.startsWith('script_') &&
            !curve.attribute.startsWith('typetree_') &&
            !curve.attribute.startsWith('material.')) {
          unknown[curve.attribute] = (unknown[curve.attribute] ?? 0) + 1;
        }
      }
    }
    expect(unknown, isEmpty, reason: '未知属性：$unknown');
  });
}
