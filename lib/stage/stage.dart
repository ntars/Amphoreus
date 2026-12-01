import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 1920×1080 固定舞台。
///
/// 缩放语义与 Unity `CanvasScaler` 的
/// `ScaleWithScreenSize + ScreenMatchMode.MatchWidthOrHeight(match = 0.5)` 一致：
/// `scale = sqrt(w / 1920) * sqrt(h / 1080)`（§2.5.1）。
/// 写成 `min()` 或 `max()` 会在非 16:9 屏幕上对不上。
class Stage extends StatelessWidget {
  const Stage({super.key});

  static const double refW = 1920;
  static const double refH = 1080;
  static const double match = 0.5;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF11111A),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          if (c.maxWidth <= 0 || c.maxHeight <= 0) {
            return const SizedBox.shrink();
          }
          final double scale = math.pow(c.maxWidth / refW, match).toDouble() *
              math.pow(c.maxHeight / refH, match).toDouble();
          return Center(
            child: Transform.scale(
              scale: scale,
              child: const SizedBox(
                width: refW,
                height: refH,
                child: ColoredBox(color: Color(0xFF000000)),
              ),
            ),
          );
        },
      ),
    );
  }
}
