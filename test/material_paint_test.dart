/// 材质绘制的像素测试。
///
/// 三层断言，缺一层都不算证明：
///   1. **接管**：给了注册表 + 非空 `material` 时，`paintWithMaterial` 返回 true；
///   2. **像素真的变了**：同一节点带材质与不带材质，输出字节不同；
///   3. **无材质零影响**：`material` 为空时两路输出**完全相同**——
///      这是 `gate_pixel` diff=0 的前提，也证明材质分支不会污染现有基线。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:amphoreus/models/node.dart';
import 'package:amphoreus/render/material.dart';
import 'package:amphoreus/render/material_paint.dart';
import 'package:amphoreus/render/painter.dart';

MaterialParams loadMat(String f) => MaterialParams.fromJson(
      jsonDecode(File('app/data/materials/$f').readAsStringSync())
          as Map<String, Object?>,
    );

/// 造一张纯色图。
Future<ui.Image> solid(int w, int h, Color c) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas cv = Canvas(rec);
  cv.drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = c,
  );
  return rec.endRecording().toImage(w, h);
}

/// 造一张四象限图（左上红、右上绿、左下蓝、右下黄）。
///
/// **第一版用的是「左红右蓝」两色竖条，测不出竖向平铺**：Scanline 的
/// `_MainTex.scale=(1,2)` 把 40×40 压成 200×100 再竖排两次，而竖条在 y 方向
/// 是纯色，压完排两次和整图拉伸**逐像素相同**——测试因此假绿。
/// 四象限在 x/y 两个方向都有边界，任何轴向的缩放或平铺都会改变结果。
Future<ui.Image> quadrants(int w, int h) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas cv = Canvas(rec);
  final double hw = w / 2, hh = h / 2;
  cv.drawRect(Rect.fromLTWH(0, 0, hw, hh),
      Paint()..color = const Color(0xFFFF0000));
  cv.drawRect(Rect.fromLTWH(hw, 0, hw, hh),
      Paint()..color = const Color(0xFF00FF00));
  cv.drawRect(Rect.fromLTWH(0, hh, hw, hh),
      Paint()..color = const Color(0xFF0000FF));
  cv.drawRect(Rect.fromLTWH(hw, hh, hw, hh),
      Paint()..color = const Color(0xFFFFFF00));
  return rec.endRecording().toImage(w, h);
}

Future<Uint8List> pixels(ui.Image img) async {
  final ByteData? bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return bd!.buffer.asUint8List();
}

/// 用 painter 画一帧，返回像素。
Future<Uint8List> renderFrame({
  required List<Node> nodes,
  required Map<String, ui.Image> cache,
  Map<String, MaterialParams> materials = const <String, MaterialParams>{},
  double time = 0,
}) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas cv = Canvas(rec);
  NodePainter(
    nodes: nodes,
    imageCache: cache,
    materials: materials,
    timeSeconds: time,
    wireframe: false,
    showRoot: true,
  ).paint(cv, const Size(200, 200));
  final ui.Image out = await rec.endRecording().toImage(200, 200);
  return pixels(out);
}

Node mkNode({required String material}) {
  final Map<String, Object?> json = <String, Object?>{
    'id': 'n-0000',
    'path': 'Root/Pic',
    'cls': 'n-image',
    'parent': null,
    'depth': 0,
    'box': <String, Object?>{'l': 0, 't': 0, 'w': 200, 'h': 200},
    'abs': <String, Object?>{'l': 0, 't': 0, 'w': 200, 'h': 200},
    'pivot': <double>[0.5, 0.5],
    'rot': 0,
    'scale': <double>[1, 1],
    'active': true,
    'selfActive': true,
    'alpha': 1,
    'selfAlpha': 1,
    'order': 0,
    'layer': 0,
    'img': <String, Object?>{
      'src': 'pic',
      'sprite': 'pic',
      'file': 'pic.png',
      'resolved': true,
      'mode': 'simple',
      'fill': null,
      'fillAmount': 1,
      'slice': <int>[],
      'tint': 'color',
      'size': <int>[100, 100],
      'color': '#ffffff',
      'colorAlpha': 1,
      'aspect': 'stretch',
      'raycast': false,
      'material': material,
    },
    'text': null,
    'mask': null,
    'maskKind': null,
    'maskType': null,
    'reverseMask': false,
    'layout': null,
    'spine': null,
    'clip': <Object?>[],
    'hit': false,
    'source': <String, Object?>{
      'aabb': <String, Object?>{'xMin': 0, 'yMin': 0, 'xMax': 200, 'yMax': 200},
      'local': <String, Object?>{'l': 0, 't': 0, 'w': 200, 'h': 200},
    },
  };
  return Node.fromJson(json);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ui.Image split;

  setUpAll(() async => split = await quadrants(40, 40));

  test('paintWithMaterial 对 UVMove 返回 true（接管成功）', () async {
    final MaterialParams m = loadMat('UI_TarotBookEntry_1002_UVMove_Data.json');
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas cv = Canvas(rec);
    final bool took = paintWithMaterial(
      canvas: cv,
      rect: const Rect.fromLTWH(0, 0, 200, 200),
      img: mkNode(material: m.name).img!,
      sprite: split,
      materials: <String, MaterialParams>{m.name: m},
      seconds: 0,
      alpha: 1,
    );
    expect(took, isTrue);
  });

  test('未注册的材质名不接管，回退普通绘制', () async {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final bool took = paintWithMaterial(
      canvas: Canvas(rec),
      rect: const Rect.fromLTWH(0, 0, 200, 200),
      img: mkNode(material: 'NoSuchMaterial').img!,
      sprite: split,
      materials: const <String, MaterialParams>{},
      seconds: 0,
      alpha: 1,
    );
    expect(took, isFalse);
  });

  test('material 为空时，带不带注册表输出完全相同', () async {
    final ui.Image sprite = await solid(40, 40, const Color(0xFFFF8800));
    final Map<String, ui.Image> cache = <String, ui.Image>{'pic.png': sprite};
    final MaterialParams m = loadMat('UI_TarotBookEntry_1002_UVMove_Data.json');
    final Uint8List a = await renderFrame(
      nodes: <Node>[mkNode(material: '')],
      cache: cache,
    );
    final Uint8List b = await renderFrame(
      nodes: <Node>[mkNode(material: '')],
      cache: cache,
      materials: <String, MaterialParams>{m.name: m},
      time: 7.5,
    );
    expect(b, equals(a), reason: '无材质节点必须与材质分支完全无关');
  });

  test('带材质节点与不带材质节点输出不同（材质真的生效）', () async {
    final Map<String, ui.Image> cache = <String, ui.Image>{'pic.png': split};
    final MaterialParams m = loadMat('UI_TarotBook_Error_1001_Scanline.json');
    final Uint8List plain = await renderFrame(
      nodes: <Node>[mkNode(material: '')],
      cache: cache,
    );
    final Uint8List withMat = await renderFrame(
      nodes: <Node>[mkNode(material: m.name)],
      cache: cache,
      materials: <String, MaterialParams>{m.name: m},
      time: 0.5,
    );
    expect(withMat, isNot(equals(plain)));
  });

  test('时间推进会改变输出（动画真的在动）', () async {
    final Map<String, ui.Image> cache = <String, ui.Image>{'pic.png': split};
    final MaterialParams m = loadMat('UI_TarotBook_Error_1001_Scanline.json');
    final Map<String, MaterialParams> reg = <String, MaterialParams>{m.name: m};
    final Uint8List t0 = await renderFrame(
      nodes: <Node>[mkNode(material: m.name)],
      cache: cache,
      materials: reg,
    );
    final Uint8List t3 = await renderFrame(
      nodes: <Node>[mkNode(material: m.name)],
      cache: cache,
      materials: reg,
      time: 3,
    );
    expect(t3, isNot(equals(t0)), reason: 'Scanline 应按 _MainSpeed.y 滚动');
  });

  test('scale 极大（重复上万次）时拒画，不炸帧', () async {
    // 注意方向：`scale` 是**贴图坐标**的缩放，scale 越大 = 贴图在屏幕上重复
    // 越多。第一版我写成 scale=0.001 并期望拒画——那反而意味着几乎不重复
    // （200/0.001=200000 宽的单个 tile，只需 9 块），断言方向反了。
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final int n = paintUvTiled(
      canvas: Canvas(rec),
      rect: const Rect.fromLTWH(0, 0, 200, 200),
      sprite: split,
      uv: const UvTransform(1000, 1000, 0, 0),
      alpha: 1,
    );
    expect(n, 0, reason: '1002×1002 块超过 kMaxMaterialTiles，应拒画');
  });

  test('scale 很小（几乎不重复）时仍能画', () async {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final int n = paintUvTiled(
      canvas: Canvas(rec),
      rect: const Rect.fromLTWH(0, 0, 200, 200),
      sprite: split,
      uv: const UvTransform(0.5, 0.5, 0, 0),
      alpha: 1,
    );
    expect(n, greaterThan(0));
    expect(n, lessThanOrEqualTo(kMaxMaterialTiles));
  });

  test('相位折回后 tile 数仍然有界', () async {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final int n = paintUvTiled(
      canvas: Canvas(rec),
      rect: const Rect.fromLTWH(0, 0, 200, 200),
      sprite: split,
      uv: const UvTransform(1, 2, -1000.25, 53.5),
      alpha: 1,
    );
    expect(n, greaterThan(0));
    expect(n, lessThanOrEqualTo(kMaxMaterialTiles));
  });
}
