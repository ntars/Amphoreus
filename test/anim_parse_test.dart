import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/anim/clip.dart';
import 'package:flutter_test/flutter_test.dart';

/// 动画解析测试（手册 T-M1-04）：37 clip / 802 曲线 / 1841 关键帧。
void main() {
  final Directory root = Directory.current;
  final Directory clipDir = Directory('${root.path}/app/data/anim/clips');
  late final List<File> files = clipDir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.json') && !f.uri.pathSegments.last.startsWith('_'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
  late final List<Clip> clips = <Clip>[
    for (final File f in files)
      Clip.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>),
  ];

  test('clip 文件数 = 37', () {
    expect(files.length, 37);
    expect(clips.length, 37);
  });

  test('曲线总数 = 802，关键帧总数 = 1841', () {
    final int curves = clips.fold<int>(0, (int sum, Clip c) => sum + c.curves.length);
    final int keyframes = clips.fold<int>(0, (int sum, Clip c) => sum + c.keyframeCount);
    expect(curves, 802);
    expect(keyframes, 1841);
  });

  test('与 _index.json 的统计一致（索引不自证，逐条对账）', () {
    final File indexFile = File('${root.path}/app/data/anim/clips/_index.json');
    final Map<String, dynamic> index =
        jsonDecode(indexFile.readAsStringSync()) as Map<String, dynamic>;
    expect(index['clips'], 37);
    expect(index['curves'], 802);
    expect(index['keyframes'], 1841);

    final Map<String, int> curveCounts = <String, int>{
      for (final Clip c in clips) c.name: c.curves.length,
    };
    for (final dynamic raw in index['entries'] as List<dynamic>) {
      final Map<String, dynamic> entry = raw as Map<String, dynamic>;
      final String name = entry['name'] as String;
      expect(curveCounts[name], entry['curves'], reason: '$name 曲线数不一致');
      final Clip clip = clips.firstWhere((Clip c) => c.name == name);
      expect(clip.keyframeCount, entry['keyframes'], reason: '$name 关键帧数不一致');
      expect(clip.duration, closeTo((entry['duration'] as num).toDouble(), 1e-6),
          reason: '$name 时长不一致');
      expect(clip.loop, entry['loop'], reason: '$name 循环标记不一致');
    }
  });

  test('每条曲线的关键帧时间单调不减，且不超出 clip 时长', () {
    for (final Clip clip in clips) {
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
    };
    final Map<String, int> unknown = <String, int>{};
    for (final Clip clip in clips) {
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
