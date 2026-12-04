// debug_overlay —— M3 渲染层调试覆盖层（T-M3-06）。
//
// 提供运行时调试信息可视化：
// - FPS 计数器
// - 节点统计（总数/可见/隐藏）
// - 当前状态信息
// - 内存/性能指标（基础版）

import 'package:flutter/widgets.dart';

/// 调试覆盖层绘制器。
class DebugOverlayPainter extends CustomPainter {
  DebugOverlayPainter({
    required this.fps,
    required this.nodeCount,
    required this.visibleCount,
    required this.currentState,
    required this.frameTimeMs,
  });

  final double fps;
  final int nodeCount;
  final int visibleCount;
  final String currentState;
  final double frameTimeMs;

  @override
  void paint(Canvas canvas, Size size) {
    // 半透明背景面板（左上角）
    final Rect panelRect = Rect.fromLTWH(8, 8, 280, 140);
    final Paint backgroundPaint = Paint()
      ..color = const Color(0x99000000)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(panelRect, const Radius.circular(8)),
      backgroundPaint,
    );

    // 文字样式（内联使用）
    const TextStyle ts = TextStyle(color: Color(0xFF00FF00), fontSize: 12, fontFamily: 'monospace');

    final TextPainter tp = TextPainter(
      text: const TextSpan(text: 'AMPHOREUS DEBUG', style: TextStyle(fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    );
    tp.layout();
    tp.paint(canvas, const Offset(16, 16));

    // FPS
    _drawText(canvas, 'FPS: ${fps.toStringAsFixed(1)}', 16, 48, ts);
    // 帧时间
    _drawText(canvas, 'Frame: ${frameTimeMs.toStringAsFixed(2)}ms', 16, 64, ts);
    // 当前状态
    _drawText(canvas, 'State: $currentState', 16, 80, ts);
    // 节点统计
    _drawText(canvas, 'Nodes: $visibleCount/$nodeCount visible', 16, 96, ts);
    // 内存估算（简单版）
    _drawText(canvas, 'Mem: ~${(nodeCount * 0.5).toStringAsFixed(0)}KB', 16, 112, ts);
    // 提示
    _drawText(canvas, '[H] 切换调试 | [R] 重载', 16, 128, ts);
  }

  void _drawText(Canvas canvas, String text, double x, double y, TextStyle style) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    );
    tp.layout();
    tp.paint(canvas, Offset(x, y));
  }

  @override
  bool shouldRepaint(covariant DebugOverlayPainter oldDelegate) {
    return fps != oldDelegate.fps ||
        nodeCount != oldDelegate.nodeCount ||
        visibleCount != oldDelegate.visibleCount ||
        currentState != oldDelegate.currentState ||
        frameTimeMs != oldDelegate.frameTimeMs;
  }
}

/// 调试覆盖层 Widget。
class DebugOverlay extends StatelessWidget {
  const DebugOverlay({super.key, required this.fps, required this.nodeCount, required this.visibleCount, required this.currentState, required this.frameTimeMs});

  final double fps;
  final int nodeCount;
  final int visibleCount;
  final String currentState;
  final double frameTimeMs;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(280, 140),
      painter: DebugOverlayPainter(
        fps: fps,
        nodeCount: nodeCount,
        visibleCount: visibleCount,
        currentState: currentState,
        frameTimeMs: frameTimeMs,
      ),
    );
  }
}
