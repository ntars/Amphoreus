/// 材质求值的数值测试。
///
/// 这些断言用的是 `app/data/materials.json` 里的**真实参数**，
/// 不是编的期望值——所以它们证明的是「按 Unity 语义算对了」，
/// 而不是「代码等于自己」。
///
/// 三个 kind 的参数来源：
///   · `UI_TarotBookEntry_1002_UVMove_Data`：`_MainSpeed=(0,0.06,2,1)`、
///     `_MaskSpeed=(0,1,0.2,1)`、`_MainTex.scale=(1,1)`、`_MaskTex.scale=(1,0.3)`
///   · `UI_TarotBook_Error_1001_Scanline`：`_MainSpeed=(0,-0.1,1,0)`、
///     `_MainTex.scale=(1,2)`
///   · `UI_TarotBook_1071_OneChannel`：`_MainChannel=(0,1,1,1)`
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:amphoreus/render/material.dart';

MaterialParams load(String fileName) {
  final File f = File('app/data/materials/$fileName');
  final Map<String, Object?> j =
      jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
  return MaterialParams.fromJson(j);
}

void main() {
  group('UVMove', () {
    late MaterialParams m;
    setUp(() => m = load('UI_TarotBookEntry_1002_UVMove_Data.json'));

    test('参数确实读进来了', () {
      expect(m.kind, 'UVMove');
      expect(m.vec('_MainSpeed'), <double>[0, 0.06, 2, 1]);
      expect(m.vec('_MaskSpeed'), <double>[0, 1, 0.2, 1]);
      expect(m.textures['_MaskTex']!.scaleY, 0.3);
    });

    test('t=0 时偏移为 0，缩放来自贴图 tiling', () {
      final UvMoveSample s = evaluateUvMove(m, 0);
      expect(s.main.offsetX, 0);
      expect(s.main.offsetY, 0);
      expect(s.main.scaleX, 1);
      expect(s.main.scaleY, 1);
      expect(s.mask.scaleY, 0.3);
    });

    test('主贴图 y 向按 0.06/s 平移', () {
      final UvMoveSample s = evaluateUvMove(m, 10);
      expect(s.main.offsetX, closeTo(0, 1e-12));
      expect(s.main.offsetY, closeTo(0.6, 1e-12));
    });

    test('遮罩贴图 y 向按 1/s 平移（与主贴图不同速）', () {
      final UvMoveSample s = evaluateUvMove(m, 10);
      expect(s.mask.offsetY, closeTo(10, 1e-12));
    });

    test('apply 把 uv 映射为 uv*scale+offset', () {
      final UvMoveSample s = evaluateUvMove(m, 1);
      final (double u, double v) = s.main.apply(0.5, 0.5);
      expect(u, closeTo(0.5, 1e-12));
      expect(v, closeTo(0.56, 1e-12));
    });
  });

  group('Scanline', () {
    late MaterialParams m;
    setUp(() => m = load('UI_TarotBook_Error_1001_Scanline.json'));

    test('竖向 tiling 就是扫描线密度，速度是 _MainSpeed.y', () {
      final ScanlineSample s = evaluateScanline(m, 0);
      expect(s.tilingY, 2);
      expect(s.speedY, -0.1);
    });

    test('随时间向下滚动', () {
      final ScanlineSample s = evaluateScanline(m, 5);
      expect(s.uv.offsetY, closeTo(-0.5, 1e-12));
    });

    test('周期 = 1/|speed|', () {
      final ScanlineSample s = evaluateScanline(m, 0);
      expect(s.periodSeconds, closeTo(10, 1e-12));
    });

    test('速度 0 时无周期', () {
      final MaterialParams zero = MaterialParams(
        name: 'x',
        kind: 'Scanline',
        floats: const <String, double>{},
        colors: const <String, List<double>>{
          '_MainSpeed': <double>[0, 0, 0, 0],
        },
        textures: const <String, TexTiling>{
          '_MainTex': TexTiling(scaleX: 1, scaleY: 1, offsetX: 0, offsetY: 0),
        },
      );
      expect(evaluateScanline(zero, 1).periodSeconds, isNull);
    });
  });

  group('OneChannel', () {
    late MaterialParams m;
    setUp(() => m = load('UI_TarotBook_1071_OneChannel.json'));

    test('_MainChannel=(0,1,1,1) 丢掉红通道', () {
      expect(m.vec('_MainChannel'), <double>[0, 1, 1, 1]);
      final List<double> out =
          evaluateOneChannel(m, <double>[0.8, 0.6, 0.4, 1.0]);
      expect(out[0], 0);
      expect(out[1], closeTo(0.6, 1e-12));
      expect(out[2], closeTo(0.4, 1e-12));
      expect(out[3], 1.0);
    });

    test('输入色为白时输出等于通道掩码', () {
      final List<double> out =
          evaluateOneChannel(m, <double>[1, 1, 1, 1]);
      expect(out, <double>[0, 1, 1, 1]);
    });
  });

  group('分派与许可', () {
    test('implementedKinds 只含真实现过的三种', () {
      expect(implementedKinds, <String>{'UVMove', 'Scanline', 'OneChannel'});
    });

    test('未实现的 kind 返回 null，不装作求值', () {
      final MaterialParams dissolve = load('UI_TarotBook_1039_Dissolve_1.json');
      expect(evaluate(dissolve, 1), isNull);
    });

    test('三个已实现 kind 都能求值', () {
      for (final String f in <String>[
        'UI_TarotBookEntry_1002_UVMove_Data.json',
        'UI_TarotBook_Error_1001_Scanline.json',
        'UI_TarotBook_1071_OneChannel.json',
      ]) {
        final MaterialParams m = load(f);
        expect(evaluate(m, 1), isNotNull, reason: f);
        expect(implementedKinds.contains(m.kind), isTrue, reason: f);
      }
    });
  });

  group('Mathf.Repeat', () {
    test('折回 [0, length)', () {
      expect(mathfRepeat(0.25, 1), closeTo(0.25, 1e-12));
      expect(mathfRepeat(1.0, 1), closeTo(0, 1e-12));
      expect(mathfRepeat(2.75, 1), closeTo(0.75, 1e-12));
    });

    test('负值折回正区间', () {
      expect(mathfRepeat(-0.25, 1), closeTo(0.75, 1e-12));
      expect(mathfRepeat(-1.5, 1), closeTo(0.5, 1e-12));
    });

    test('length 为 0 时返回 0 而不是 NaN', () {
      expect(mathfRepeat(5, 0), 0);
    });
  });
}
