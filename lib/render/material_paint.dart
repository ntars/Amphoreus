/// 材质绘制 —— 把 [MaterialParams] 的 UV 变换落到画布上。
///
/// ## 为什么单独一个文件
///
/// `lib/render/material.dart` 只做**求值**（参数 → 数字），不碰 `Canvas`。
/// 这样求值能被纯数值测试钉住，而绘制能被像素测试钉住，两者不互相掩护。
///
/// ## 绘制语义
///
/// Unity 里 `_MainTex` 的 `scale`/`offset` 是**贴图坐标**的仿射变换：
/// 屏幕上某点 `uv` 采到的颜色是 `tex(uv * scale + offset)`。
/// 等价地在屏幕上画，就是把贴图的一个 tile 压到 `rect / scale` 大小，
/// 再按 `offset` 相位平铺——因为 `uv*scale` 让贴图在屏幕上重复 `scale` 次。
///
/// 所以：
///   · `scale = (1, 2)` → 竖向重复 2 次（Scanline 的条纹密度就是这个）
///   · `offset = (0, -0.5)` → 整体上移半个 tile
///
/// ## 分支隔离
///
/// 只有 `img.material` 非空才走这里。十态节点当前**全部为空**，
/// 所以此文件对现有像素基线零影响——`gate_pixel` 的 diff 应保持 0。
library;

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/image_comp.dart';
import 'material.dart';

/// 单次材质绘制可能产生的最大 tile 数。
///
/// `scale` 来自客户端数据，理论上可以很大；超过这个数说明参数异常
/// （或贴图极小），此时**不画**而不是画几十万块把帧拖死。
const int kMaxMaterialTiles = 4096;

/// 把 [sample] 的 UV 变换平铺画出。
///
/// 返回实际画的 tile 数；0 表示没画（调用方据此决定是否回退到普通绘制）。
int paintUvTiled({
  required Canvas canvas,
  required Rect rect,
  required ui.Image sprite,
  required UvTransform uv,
  required double alpha,
}) {
  if (rect.width <= 0 || rect.height <= 0) return 0;
  if (uv.scaleX == 0 || uv.scaleY == 0) return 0;

  final double tileW = rect.width / uv.scaleX;
  final double tileH = rect.height / uv.scaleY;
  if (tileW <= 0 || tileH <= 0) return 0;

  // 相位用 `Mathf.Repeat` 折到 [0,1)，与 Unity 一致：offset 是周期量，
  // 不做折回会让 tile 从很远的负坐标开始画，白白多出成百上千块。
  final double phaseX = mathfRepeat(uv.offsetX, 1);
  final double phaseY = mathfRepeat(uv.offsetY, 1);

  // tile 从 rect 左边界向左延伸 phaseX 个 tile 宽，保证右侧也被覆盖。
  final double startX = rect.left - phaseX * tileW;
  final double startY = rect.top - phaseY * tileH;

  final int cols = (rect.width / tileW).ceil() + 2;
  final int rows = (rect.height / tileH).ceil() + 2;
  if (cols * rows > kMaxMaterialTiles) return 0;

  final Paint p = Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(255, 255, 255, alpha);

  canvas.save();
  canvas.clipRect(rect);
  int drawn = 0;
  for (int r = 0; r < rows; r++) {
    for (int c = 0; c < cols; c++) {
      final Rect dst = Rect.fromLTWH(
        startX + c * tileW,
        startY + r * tileH,
        tileW,
        tileH,
      );
      canvas.drawImageRect(
        sprite,
        Rect.fromLTWH(0, 0, sprite.width.toDouble(), sprite.height.toDouble()),
        dst,
        p,
      );
      drawn++;
    }
  }
  canvas.restore();
  return drawn;
}

/// 按材质绘制图片。返回是否成功接管（false 表示调用方应回退到普通绘制）。
///
/// [materials] 是名字到参数的注册表；缺失名字时回退——**不猜**一个默认材质。
bool paintWithMaterial({
  required Canvas canvas,
  required Rect rect,
  required ImageComp img,
  required ui.Image sprite,
  required Map<String, MaterialParams> materials,
  required double seconds,
  required double alpha,
}) {
  if (img.material.isEmpty) return false;
  final MaterialParams? m = materials[img.material];
  if (m == null) return false;

  final Object? sample = evaluate(m, seconds, inputColor: const <double>[1, 1, 1, 1]);
  if (sample is UvMoveSample) {
    return paintUvTiled(
          canvas: canvas,
          rect: rect,
          sprite: sprite,
          uv: sample.main,
          alpha: alpha,
        ) >
        0;
  }
  if (sample is ScanlineSample) {
    return paintUvTiled(
          canvas: canvas,
          rect: rect,
          sprite: sprite,
          uv: sample.uv,
          alpha: alpha,
        ) >
        0;
  }
  // OneChannel 只改颜色不改几何：调用方用它算 tint，这里不接管绘制。
  return false;
}
