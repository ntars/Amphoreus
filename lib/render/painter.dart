/// painter —— M3 渲染层 CustomPainter（T-M3-02）。
///
/// 从 Node 数据生成 Flutter CustomPainter，实现像素级几何还原。
/// 使用方式：`CustomPaint(painter: NodePainter(node))`

import 'package:flutter/material.dart';
import '../models/node.dart';

class NodePainter extends CustomPainter {
  final Node node;

  const NodePainter(this.node);

  @override
  void paint(Canvas canvas, Size size) {
    // 根据节点类型绘制不同组件
    if (node.img != null && node.img!.resolved) {
      // 绘制 Image 组件（sprite / 九宫格 / 填充 / 颜色）
      _paintImage(canvas, size);
    }

    if (node.text != null) {
      // 绘制 Text 组件（使用 RPG_CN.ttf）
      _paintText(canvas, size);
    }

    if (node.mask != null) {
      // 绘制 Mask 组件（遮罩 + 裁剪）
      _paintMask(canvas, size);
    }

    if (node.spine != null) {
      // 绘制 Spine 骨骼动画（对应旧 spine_painter.dart）
      _paintSpine(canvas, size);
    }

    // 绘制 AABB 调试框（开发模式）
    if (node.abs.w > 0 && node.abs.h > 0) {
      _paintAABB(canvas, size);
    }
  }

  void _paintImage(Canvas canvas, Size size) {
    // TODO: 实现 Image 组件绘制（sprite / 九宫格 / 填充 / 颜色）
    // 对应旧 render.js 的 drawImage()
  }

  void _paintText(Canvas canvas, Size size) {
    // TODO: 实现 Text 组件绘制（使用 RPG_CN.ttf）
    // 对应旧 render.js 的 drawText()
  }

  void _paintMask(Canvas canvas, Size size) {
    // TODO: 实现 Mask 组件绘制（遮罩 + 裁剪）
    // 对应旧 render.js 的 drawMask()
  }

  void _paintSpine(Canvas canvas, Size size) {
    // TODO: 实现 Spine 骨骼动画绘制（对应旧 spine_painter.dart）
    // 需要 Spine 4.1.24 子集在 Dart 重实现
  }

  void _paintAABB(Canvas canvas, Size size) {
    // 绘制 AABB 调试框（开发模式）
    final Paint paint = Paint()
      ..color = const Color(0xFFFF0000).withOpacity(0.5)
      ..style = PaintingStyle.stroke;

    final Rect rect = Rect.fromLTWH(
      node.abs.l,
      node.abs.t,
      node.abs.w,
      node.abs.h,
    );

    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return oldDelegate is! NodePainter || oldDelegate.node != node;
  }
}
