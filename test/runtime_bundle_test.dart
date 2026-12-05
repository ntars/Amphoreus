import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:amphoreus/anim/bindings.dart';
import 'package:amphoreus/anim/clip.dart';
import 'package:amphoreus/anim/player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 运行时资源束验收（R-AMP-04 / R-AMP-17 的运行时一侧）。
///
/// 这组测试不看 `assets/` 源目录，而是**按 app 真正使用的 rootBundle 键**去取：
///   * 贴图 `sprites/<file>` 必须能解码成 >2px 的图（painter 就是这么判可用的）；
///   * 官方 clip 目录 `app/data/anim/clips/` 必须在构建产物里（PWA 没有 dart:io）；
///   * 绑定表里每个状态的入口 clip 必须真实存在，且曲线路径能落到本态节点上。
///
/// 曾经的事故：`sprites/` 是 241 张 70 字节占位符、`fonts/RPG_CN.ttf` 是 0 字节，
/// 门禁全绿而运行时画色块。本测试就是防这个。
/// 资源键：`img.file` 可能已带 `sprites/` 前缀，也可能没有。
///
/// 原来直接 `rootBundle.load('sprites/$file')`，在带前缀时拼成
/// `sprites/sprites/xxx.png`——**每张图都先失败一次再靠兜底救回**。
/// 这个测试因此全红（把「运行时靠异常兜底」这件事暴露了出来）。
String _assetKey(String file) =>
    file.startsWith('sprites/') ? file : 'sprites/$file';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> referencedFiles;

  setUpAll(() {
    final Set<String> files = <String>{};
    for (final String state in <String>[
      'entrance',
      'catalog',
      'bookletCover',
      'bookletPage',
      'star',
      'talk',
      'wikiDialog',
      'wikiError',
      'mail',
      'reward',
    ]) {
      final String raw = File('assets/data/states/$state.json').readAsStringSync();
      final dynamic doc = jsonDecode(raw);
      void walk(dynamic node) {
        if (node is Map<String, dynamic>) {
          final dynamic img = node['img'];
          if (img is Map<String, dynamic>) {
            final String? f = img['file'] as String?;
            if (f != null && f.isNotEmpty) files.add(f);
          }
          for (final dynamic v in node.values) {
            walk(v);
          }
        } else if (node is List) {
          for (final dynamic v in node) {
            walk(v);
          }
        }
      }

      walk(doc);
    }
    referencedFiles = files.toList()..sort();
  });

  test('每张被引用的贴图都能用运行时键解码（含官方 1px 分隔线）', () async {
    final List<String> bad = <String>[];
    for (final String file in referencedFiles) {
      try {
        final ByteData data = await rootBundle.load(_assetKey(file));
        final ui.Codec codec =
            await ui.instantiateImageCodec(data.buffer.asUint8List());
        final ui.FrameInfo frame = await codec.getNextFrame();
        if (frame.image.width == 0 || frame.image.height == 0) {
          bad.add('$file ${frame.image.width}x${frame.image.height}');
        }
      } catch (e) {
        bad.add('$file ($e)');
      }
    }
    expect(bad, isEmpty, reason: '资源束里取不到真图：${bad.take(5).join(", ")}');
  });

  test('字体 RPG_CN.ttf 非空（0 字节会让所有文字消失）', () async {
    final ByteData data = await rootBundle.load('fonts/RPG_CN.ttf');
    expect(data.lengthInBytes, greaterThan(1000000));
  });

  test('官方 clip 目录在资源束里，能加载出全部 clip（基线 83）', () async {
    final Map<String, AnimClip> clips = await AnimationPlayer.loadAllClips();
    expect(clips.length, greaterThanOrEqualTo(83));
    final AnimClip fade =
        clips['TarotBookRealMainPage_FadeIn']!;
    expect(fade.duration, greaterThan(0));
    expect(fade.curves, isNotEmpty);
  });

  test('绑定表覆盖全部状态中的六个，且入口 clip 真实存在', () async {
    final AnimBindings b = await AnimBindings.load();
    final Map<String, AnimClip> clips = await AnimationPlayer.loadAllClips();

    expect(b.totalClips, greaterThanOrEqualTo(83));
    const List<String> withClips = <String>[
      'bookletCover',
      'bookletPage',
      'catalog',
      'mail',
      'reward',
      'star',
    ];
    for (final String state in withClips) {
      final String? entrance = b.entranceClip(state);
      expect(entrance, isNotNull, reason: '$state 缺少入口 clip 绑定');
      expect(clips.containsKey(entrance), isTrue,
          reason: '$state 的入口 clip $entrance 不在 clip 目录里');
    }
    // entrance / talk / wikiDialog 的官方 clip 已从 CAB 导入并绑定，逐个校验存在性；
    // wikiError 目前没有专属动效，保持为空。
    for (final String state in <String>['entrance', 'talk', 'wikiDialog']) {
      final List<String>? names = b.stateClips[state];
      expect(names, isNotNull, reason: '$state 应有绑定 clip');
      expect(names, isNotEmpty, reason: '$state 应有绑定 clip');
      for (final String name in names!) {
        expect(clips.containsKey(name), isTrue, reason: '$state 的 clip $name 不在目录里');
      }
    }
    expect(b.stateClips['wikiError'], anyOf(isNull, isEmpty));
  });

  test('入口 clip 的 m_Alpha 曲线能落到本态节点路径上', () async {
    final AnimBindings b = await AnimBindings.load();
    final Map<String, AnimClip> clips = await AnimationPlayer.loadAllClips();

    for (final String state in <String>['catalog', 'bookletPage', 'star']) {
      final AnimClip clip = clips[b.entranceClip(state)!]!;
      final Set<String> nodePaths = <String>{};
      final dynamic doc = jsonDecode(
          File('assets/data/states/$state.json').readAsStringSync());
      void walk(dynamic n) {
        if (n is Map<String, dynamic>) {
          final dynamic p = n['path'];
          if (p is String) nodePaths.add(p);
          for (final dynamic v in n.values) {
            walk(v);
          }
        } else if (n is List) {
          for (final dynamic v in n) {
            walk(v);
          }
        }
      }

      walk(doc);

      final Map<String, Map<String, double>> at0 = clip.evaluateAttributed(0.0);
      int matched = 0;
      final List<double> alphas = <double>[];
      for (final MapEntry<String, Map<String, double>> e in at0.entries) {
        final double? a = e.value['m_Alpha'];
        if (a == null) continue;
        final String needle = '/${e.key}';
        final bool hit = e.key.isEmpty ||
            nodePaths.any((String p) => p == e.key || p.endsWith(needle));
        if (!hit) continue;
        matched++;
        alphas.add(a);
      }
      expect(matched, greaterThan(0), reason: '$state 的 m_Alpha 曲线一条都没落到节点上');
      // 官方淡入在 t=0 时应当有一批节点是「透明→不透明」的起点。
      expect(alphas.reduce((double x, double y) => x < y ? x : y), lessThan(1.0),
          reason: '$state 的淡入曲线在 t=0 全是 1.0，说明绑定错了目标');
    }
  });
}
