/// `CanvasScaler` 配置的解析与缩放语义。
///
/// 这些断言的意义：`Stage` 原来把 refW/refH/match 硬编码成常量，十态 JSON
/// 里的 `canvas` 块从第一天就有却没人读。**值恰好相同**，所以看不出问题。
/// 换成读数据之后，必须证明两件事：
///   1. 真数据解析出来的值与旧常量一致（所以像素不变）；
///   2. 数据变了，缩放公式会跟着变（所以不是假接通）。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:amphoreus/models/canvas_comp.dart';

Map<String, Object?> loadCanvas(String state) {
  final Map<String, Object?> json =
      jsonDecode(File('app/data/states/$state.json').readAsStringSync())
          as Map<String, Object?>;
  return json['canvas']! as Map<String, Object?>;
}

void main() {
  group('解析真实数据', () {
    test('entrance 的 canvas 块字段齐全', () {
      final CanvasComp c = CanvasComp.fromJson(loadCanvas('entrance'));
      expect(c.name, 'UIRoot');
      expect(c.refW, 1920);
      expect(c.refH, 1080);
      expect(c.match, 0.5);
      expect(c.scaleFactor, 1);
      expect(c.scalerMode, ScreenMatchMode.matchWidthOrHeight);
      expect(c.renderMode, CanvasRenderMode.screenSpaceCamera);
    });

    test('十态 canvas 完全一致（所以单一配置够用）', () {
      final List<String> states = <String>[
        'entrance', 'catalog', 'star', 'mail', 'reward',
        'talk', 'wikiDialog', 'wikiError', 'bookletCover', 'bookletPage',
      ];
      final Set<String> sigs = <String>{};
      for (final String s in states) {
        final CanvasComp c = CanvasComp.fromJson(loadCanvas(s));
        sigs.add('${c.refW}x${c.refH}/${c.match}/${c.scalerMode.name}');
      }
      expect(sigs.length, 1, reason: '十态若不同，单一 _canvasCfg 就是错的');
      expect(sigs.first, '1920.0x1080.0/0.5/matchWidthOrHeight');
    });
  });

  group('缩放语义', () {
    test('1920×1080 屏幕上 scale=1', () {
      final CanvasComp c = CanvasComp.fromJson(loadCanvas('entrance'));
      expect(c.scaleFor(1920, 1080), closeTo(1, 1e-12));
    });

    test('match=0.5 等于 sqrt(w/refW)*sqrt(h/refH)', () {
      final CanvasComp c = CanvasComp.fromJson(loadCanvas('entrance'));
      const double w = 2560, h = 1440;
      final double expectScale =
          math.sqrt(w / 1920) * math.sqrt(h / 1080);
      expect(c.scaleFor(w, h), closeTo(expectScale, 1e-12));
    });

    test('match=0.5 时 2560×1080 与 1920×1440 缩放相同（几何平均的对称性）',
        () {
      final CanvasComp c = CanvasComp.fromJson(loadCanvas('entrance'));
      expect(c.scaleFor(2560, 1080), closeTo(c.scaleFor(1920, 1440), 1e-12));
    });

    test('match=0 只按宽度，match=1 只按高度', () {
      const double w = 2880, h = 1080;
      final CanvasComp byW = CanvasComp.fromJson(<String, Object?>{
        'refW': 1920, 'refH': 1080, 'match': 0,
        'scalerMode': 'ScaleWithScreenSize',
      });
      final CanvasComp byH = CanvasComp.fromJson(<String, Object?>{
        'refW': 1920, 'refH': 1080, 'match': 1,
        'scalerMode': 'ScaleWithScreenSize',
      });
      expect(byW.scaleFor(w, h), closeTo(w / 1920, 1e-12));
      expect(byH.scaleFor(w, h), closeTo(h / 1080, 1e-12));
    });

    test('Expand 取较大、Shrink 取较小', () {
      final CanvasComp ex = CanvasComp.fromJson(<String, Object?>{
        'refW': 1920, 'refH': 1080, 'match': 0.5, 'scalerMode': 'Expand',
      });
      final CanvasComp sh = CanvasComp.fromJson(<String, Object?>{
        'refW': 1920, 'refH': 1080, 'match': 0.5, 'scalerMode': 'Shrink',
      });
      // 2880x1080：宽比 1.5、高比 1.0
      expect(ex.scaleFor(2880, 1080), closeTo(1.5, 1e-12));
      expect(sh.scaleFor(2880, 1080), closeTo(1.0, 1e-12));
    });

    test('refW 变了缩放会跟着变（证明真的在读数据）', () {
      const double w = 3840, h = 2160;
      final CanvasComp a = CanvasComp.fromJson(<String, Object?>{
        'refW': 1920, 'refH': 1080, 'match': 0.5,
        'scalerMode': 'ScaleWithScreenSize',
      });
      final CanvasComp b = CanvasComp.fromJson(<String, Object?>{
        'refW': 3840, 'refH': 2160, 'match': 0.5,
        'scalerMode': 'ScaleWithScreenSize',
      });
      expect(a.scaleFor(w, h), closeTo(2.0, 1e-12));
      expect(b.scaleFor(w, h), closeTo(1.0, 1e-12));
    });
  });

  group('退化输入不崩、不猜 0', () {
    test('空对象全用 fallback 值', () {
      final CanvasComp c = CanvasComp.fromJson(<String, Object?>{});
      expect(c.refW, CanvasComp.fallback.refW);
      expect(c.refH, CanvasComp.fallback.refH);
      expect(c.match, CanvasComp.fallback.match);
    });

    test('refW=0 时缩放回 1，不产生 Infinity', () {
      final CanvasComp c = CanvasComp.fromJson(<String, Object?>{
        'refW': 0, 'refH': 1080, 'match': 0.5,
      });
      expect(c.scaleFor(1920, 1080), 1);
    });

    test('屏幕尺寸为 0 时缩放回 1', () {
      final CanvasComp c = CanvasComp.fromJson(loadCanvas('entrance'));
      expect(c.scaleFor(0, 0), 1);
      expect(c.scaleFor(-100, 500), 1);
    });

    test('未知 renderMode/scalerMode 落到默认分支而非抛异常', () {
      final CanvasComp c = CanvasComp.fromJson(<String, Object?>{
        'renderMode': 'SomethingNew',
        'scalerMode': 'SomethingNew',
        'refW': 1920, 'refH': 1080, 'match': 0.5,
      });
      expect(c.renderMode, CanvasRenderMode.screenSpaceCamera);
      expect(c.scalerMode, ScreenMatchMode.matchWidthOrHeight);
    });
  });
}
