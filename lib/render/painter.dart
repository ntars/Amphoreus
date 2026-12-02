/// painter —— M3 渲染层 CustomPainter（T-M3-02）。
///
/// 从 Node 数据生成 Flutter CustomPainter，按几何 + 颜色 + 文本还原十态界面。
///
/// 绘制顺序严格按 Unity 渲染序：先 `layer`，再 `depth`，再 `order`。
/// 素材缺失时画带正确颜色/透明度的色块而不是空白，避免静默丢件。

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/box.dart';
import '../models/image_comp.dart';
import '../models/mask_comp.dart';
import '../models/node.dart';
import '../models/text_comp.dart';

/// 单个状态的一层绘制器。
class NodePainter extends CustomPainter {
  NodePainter({
    required this.nodes,
    this.imageCache = const <String, ui.Image>{},
    this.debugBoxes = false,
    this.showText = true,
    this.wireframe = true,
  });

  /// 已按渲染序排序的节点表。
  final List<Node> nodes;
  final Map<String, ui.Image> imageCache;
  final bool debugBoxes;
  final bool showText;

  /// 结构视图：素材未就位时用描边 + 淡填充显示节点边界，
  /// 让布局可读（这不是复刻效果，是 M3 几何验证视图）。
  final bool wireframe;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    for (final Node node in nodes) {
      if (!node.active || !node.selfActive) continue;
      if (node.alpha <= 0.004) continue;
      final Box abs = node.abs;
      if (abs.isEmpty) continue;

      canvas.save();
      canvas.translate(abs.l + abs.w * 0.5, abs.t + abs.h * 0.5);
      if (node.rot != 0) canvas.rotate(node.rot * math.pi / 180);
      canvas.translate(-abs.w * 0.5, -abs.h * 0.5);
      final Rect rect = Rect.fromLTWH(0, 0, abs.w, abs.h);

      // 遮罩：反向遮罩要求先裁掉自身区域，本层只做裁剪近似。
      final MaskComp? mask = node.mask;
      if (mask != null && !mask.reverse) {
        canvas.clipRect(rect);
      }

      _paintImage(canvas, rect, node);
      if (wireframe) _paintWire(canvas, rect, node);
      if (showText) _paintText(canvas, rect, node);
      if (debugBoxes) _paintAABB(canvas, rect);

      canvas.restore();
    }

    canvas.restore();
  }

  void _paintImage(Canvas canvas, Rect rect, Node node) {
    final ImageComp? img = node.img;
    if (img == null) return;
    if (img.isPlaceholder) return;

    final double alpha = (node.alpha * img.colorAlpha).clamp(0.0, 1.0);
    // 1–2px 的贴图是占位件（真素材应 >= 8px），按缺失处理，走色块兜底。
    final ui.Image? sprite = imageCache[img.file];
    final bool usable =
        sprite != null && sprite.width > 2 && sprite.height > 2;
    final Color tint = _parseColor(img.color, alpha);

    if (usable) {
      final Paint p = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, alpha);
      if (img.mode == 'sliced' && img.slice.length >= 4) {
        _paintSliced(canvas, rect, sprite, img.slice, p);
      } else {
        canvas.drawImageRect(
          sprite,
          Rect.fromLTWH(0, 0, sprite.width.toDouble(), sprite.height.toDouble()),
          rect,
          p,
        );
      }
      // 着色层：Unity Image.color 是乘算，这里用 srcATop 近似。
      if (tint.a > 0) {
        canvas.saveLayer(rect, Paint());
        canvas.drawRect(rect, Paint()..color = tint..blendMode = BlendMode.srcATop);
        canvas.restore();
      }
      return;
    }

    // 素材未就位：用正确颜色画填充块，保证结构可见。
    if (tint.a <= 0.004) return;
    canvas.drawRect(rect, Paint()..color = tint);
    if (img.mode == 'sliced' && rect.width > 4 && rect.height > 4) {
      canvas.drawRect(
        rect.deflate(1),
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, alpha * 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  void _paintSliced(
    Canvas canvas,
    Rect rect,
    ui.Image sprite,
    List<double> slice,
    Paint paint,
  ) {
    // Unity RectOffset 顺序 l/b/r/t；源图像素边距。
    final double l = slice[0], b = slice[1], r = slice[2], t = slice[3];
    final double sw = sprite.width.toDouble();
    final double sh = sprite.height.toDouble();
    // 目标边距按源边距等比缩放，避免大图小画时角被拉坏。
    final double dl = math.min(l, rect.width * 0.5);
    final double dr = math.min(r, rect.width * 0.5);
    final double dt = math.min(t, rect.height * 0.5);
    final double db = math.min(b, rect.height * 0.5);

    final List<double> xs = <double>[
      rect.left,
      rect.left + dl,
      rect.right - dr,
      rect.right,
    ];
    final List<double> ys = <double>[
      rect.top,
      rect.top + dt,
      rect.bottom - db,
      rect.bottom,
    ];
    final List<double> sx = <double>[0, l, sw - r, sw];
    final List<double> sy = <double>[0, t, sh - b, sh];

    for (int row = 0; row < 3; row++) {
      for (int col = 0; col < 3; col++) {
        final Rect src = Rect.fromLTRB(sx[col], sy[row], sx[col + 1], sy[row + 1]);
        final Rect dst = Rect.fromLTRB(
          xs[col],
          ys[row],
          xs[col + 1],
          ys[row + 1],
        );
        if (src.width <= 0 || src.height <= 0 || dst.width <= 0 || dst.height <= 0) {
          continue;
        }
        canvas.drawImageRect(sprite, src, dst, paint);
      }
    }
  }

  void _paintText(Canvas canvas, Rect rect, Node node) {
    final TextComp? text = node.text;
    if (text == null || !text.hasContent) return;

    final String raw = _stripRichText(text.raw);
    if (raw.isEmpty) return;

    final double alpha = (node.alpha * text.colorAlpha).clamp(0.0, 1.0);
    if (alpha <= 0.004) return;

    final TextStyle style = TextStyle(
      fontFamily: text.font.isEmpty ? 'RPG_CN' : text.font,
      fontSize: math.max(6, text.size),
      color: _parseColor(text.color, alpha),
      height: 1.0,
      letterSpacing: text.charSpacing,
    );

    final TextPainter tp = TextPainter(
      text: TextSpan(text: raw, style: style),
      textAlign: _alignOf(text.align),
      textDirection: TextDirection.ltr,
      maxLines: 3,
    )..layout(maxWidth: rect.width > 0 ? rect.width : double.infinity);

    final double dx = switch (_alignOf(text.align)) {
      TextAlign.center => rect.left + (rect.width - tp.width) * 0.5,
      TextAlign.right => rect.right - tp.width,
      _ => rect.left,
    };
    final double dy = rect.top + (rect.height - tp.height) * 0.5;
    tp.paint(canvas, Offset(dx, dy));
  }

  /// 结构视图：按节点类型着色描边，让没有素材时也能读出布局。
  void _paintWire(Canvas canvas, Rect rect, Node node) {
    if (rect.width < 1 || rect.height < 1) return;
    // 满屏根节点不描，否则整幅图被一个大框罩住。
    if (rect.width >= 1918 && rect.height >= 1078) return;

    final bool isText = node.text != null && node.text!.hasContent;
    final bool isImg = node.img != null && !(node.img!.isPlaceholder);
    final Color color;
    if (isText) {
      color = const Color(0xFF7FE3A0);
    } else if (isImg) {
      color = const Color(0xFF5AA9E6);
    } else {
      color = const Color(0x99E0A34A);
    }
    final double a = node.alpha.clamp(0.0, 1.0);

    if (isText || isImg) {
      canvas.drawRect(
        rect,
        Paint()..color = Color.fromRGBO(
            (color.r * 255).round(), (color.g * 255).round(),
            (color.b * 255).round(), 0.10 * a),
      );
    }
    canvas.drawRect(
      rect,
      Paint()
        ..color = Color.fromRGBO(
            (color.r * 255).round(), (color.g * 255).round(),
            (color.b * 255).round(), 0.55 * a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  void _paintAABB(Canvas canvas, Rect rect) {
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0x88FF3B30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  static TextAlign _alignOf(String align) {
    final String a = align.toLowerCase();
    if (a.contains('center')) return TextAlign.center;
    if (a.contains('right')) return TextAlign.right;
    return TextAlign.left;
  }

  /// 去掉 Unity 富文本标签（`<color=...>` / `<size=...>` / `<b>` 等）。
  static String _stripRichText(String raw) {
    if (!raw.contains('<')) return raw;
    return raw.replaceAll(RegExp(r'<[^>]{1,40}>'), '');
  }

  /// `#rrggbb` / `#aarrggbb` → Color，α 用外部传入的合成值。
  static Color _parseColor(String hex, double alpha) {
    String h = hex.trim();
    if (h.startsWith('#')) h = h.substring(1);
    int rgb = 0;
    if (h.length == 6) {
      rgb = int.tryParse(h, radix: 16) ?? 0;
    } else if (h.length == 8) {
      rgb = int.tryParse(h.substring(2), radix: 16) ?? 0;
    }
    final double a = alpha.clamp(0.0, 1.0);
    return Color.fromRGBO(
      (rgb >> 16) & 0xFF,
      (rgb >> 8) & 0xFF,
      rgb & 0xFF,
      a,
    );
  }

  @override
  bool shouldRepaint(covariant NodePainter old) =>
      old.nodes != nodes ||
      old.imageCache != imageCache ||
      old.debugBoxes != debugBoxes ||
      old.showText != showText ||
      old.wireframe != wireframe;
}