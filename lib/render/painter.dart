// painter —— M3 渲染层 CustomPainter（T-M3-02）。

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/box.dart';
import '../models/image_comp.dart';
import '../models/layout_comp.dart';
import '../models/mask_comp.dart';
import '../models/node.dart';
import '../models/text_comp.dart';
import 'sdf_loader.dart';

/// 单个状态的一层绘制器。
class NodePainter extends CustomPainter {
  NodePainter({
    required this.nodes,
    this.imageCache = const <String, ui.Image>{},
    this.sdfAtlases = const <String, ui.Image>{},
    this.sdfCharPositions = const <String, dynamic>{},
    this.layoutBoxes = const <Box>[],
    this.debugBoxes = false,
    this.showText = true,
    this.wireframe = true,
    this.showRoot = false,
    this.alphaOverlay = const <String, double>{},
  });

  /// 已按渲染序排序的节点表。
  final List<Node> nodes;
  final Map<String, ui.Image> imageCache;
  final Map<String, ui.Image> sdfAtlases;
  final Map<String, dynamic> sdfCharPositions; // 从 sdf_char_mapping.json 预加载
  final List<Box> layoutBoxes; // 布局计算结果（LayoutGroup / ContentSizeFitter 等）
  final bool debugBoxes;
  final bool showText;

  /// 结构视图：素材未就位时用描边 + 淡填充显示节点边界，
  /// 让布局可读（这不是复刻效果，是 M3 几何验证视图）。
  final bool wireframe;

  /// 是否显示满屏根节点的 wireframe（默认隐藏，避免整幅图被一个大框罩住）。
  final bool showRoot;

  /// 官方 AnimationClip 驱动的透明度覆盖表：节点路径 → **绝对** alpha。
  ///
  /// Unity 里 `m_Alpha` 曲线是 Graphic 的绝对透明度（0→1），不是乘数，
  /// 所以这里覆盖而不是相乘；表里没有的节点保持状态数据里的 alpha。
  /// 由 `AnimationPlayer` 求值得到（见 `Stage`），空表即静态姿态。
  final Map<String, double> alphaOverlay;

  /// 节点当前有效透明度：动画覆盖优先，否则用数据里的值。
  double _effAlpha(Node node) =>
      (alphaOverlay[node.path] ?? node.alpha).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    for (final Node node in nodes) {
      if (!node.active || !node.selfActive) continue;
      if (_effAlpha(node) <= 0.004) continue;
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
      // 布局组件：LayoutElement / HorizontalLayoutGroup / VerticalLayoutGroup 等。
      if (node.layout != null) _paintLayout(canvas, rect, node);
      // 遮罩精灵：如果节点有 maskSprite，渲染实际遮罩图像。
      _paintMaskSprite(canvas, rect, node);
      // 根节点默认隐藏 wireframe，除非 showRoot=true。
      final bool isFullCanvas = rect.width >= 1918 && rect.height >= 1078;
      if (wireframe && (!isFullCanvas || showRoot)) _paintWire(canvas, rect, node);
      if (showText) _paintText(canvas, rect, node);
      if (debugBoxes) _paintAABB(canvas, rect);
      // 布局计算结果：用青色虚线框标注 LayoutGroup / ContentSizeFitter 等。
      _paintLayoutBoxes(canvas, rect);

      canvas.restore();
    }

    canvas.restore();
  }

  void _paintImage(Canvas canvas, Rect rect, Node node) {
    final ImageComp? img = node.img;
    if (img == null) return;
    if (img.isPlaceholder) return;

    final double alpha = (_effAlpha(node) * img.colorAlpha).clamp(0.0, 1.0);
    // 只要有真图就画。官方素材里存在 39×2 的 1px 分隔线（`LineDot5PxH`），
    // 按尺寸阈值判「不可用」会把它们错当成缺图、退化成色块。
    // 占位件已由上面的 `img.isPlaceholder` 拦掉。
    final ui.Image? sprite = imageCache[img.file];
    final bool usable = sprite != null && sprite.width > 0 && sprite.height > 0;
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

  /// 布局组件渲染：LayoutElement / HorizontalLayoutGroup / VerticalLayoutGroup。
  void _paintLayout(Canvas canvas, Rect rect, Node node) {
    final LayoutComp layout = node.layout!;

    // GraphicRaycaster：纯交互层，无视觉输出。
    if (layout.component == 'GraphicRaycaster') return;

    final Rect r = rect.deflate(1);

    // LayoutElement：强制尺寸约束，用黄色实线框标注。
    if (layout.isLayoutElement) {
      final double? fw = layout.forcedWidth;
      final double? fh = layout.forcedHeight;
      if (fw != null || fh != null) {
        canvas.drawRect(r, Paint()..color = const Color(0xFFFFD700)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      }
      return;
    }

    // HorizontalLayoutGroup / VerticalLayoutGroup：用蓝色实线框标注组边界。
    if (layout.isHorizontalGroup || layout.isVerticalGroup) {
      canvas.drawRect(r, Paint()..color = const Color(0xFF87CEEB)..style = PaintingStyle.stroke..strokeWidth = 1.0);
      // 标注间距值。
      final double? spacing = layout.horizontalSpacing ?? layout.verticalSpacing;
      if (spacing != null && spacing > 0) {
        final TextPainter tp = TextPainter(
          text: TextSpan(
            text: 'spacing=$spacing',
            style: const TextStyle(fontSize: 8, color: Color(0xFF87CEEB)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(rect.left + 2, rect.bottom - tp.height - 2));
      }
      return;
    }

    // ContentSizeFitter：用绿色实线框标注。
    if (layout.isContentSizeFitter) {
      canvas.drawRect(r, Paint()..color = const Color(0xFF98FB98)..style = PaintingStyle.stroke..strokeWidth = 1.0);
      return;
    }

    // AspectRatioFitter：用橙色实线框标注。
    if (layout.component == 'AspectRatioFitter') {
      canvas.drawRect(r, Paint()..color = const Color(0xFFFFA500)..style = PaintingStyle.stroke..strokeWidth = 1.0);
      return;
    }

    // 未知布局组件：用灰色实线框标注。
    canvas.drawRect(r, Paint()..color = const Color(0xFF808080)..style = PaintingStyle.stroke..strokeWidth = 1.0);
  }

  /// 遮罩精灵渲染：如果节点有 maskSprite，在 rect 内绘制实际遮罩图像。
  void _paintMaskSprite(Canvas canvas, Rect rect, Node node) {
    final MaskComp? mask = node.mask;
    if (mask == null || mask.sprite == null || mask.sprite!.isEmpty) return;

    // 查找对应的 sprite 贴图
    final String spriteName = mask.sprite!;
    // 注意：imageCache 的 key 是文件名（不含 sprites/ 前缀）
    final ui.Image? sprite = imageCache[spriteName];

    if (sprite != null && sprite.width > 2 && sprite.height > 2) {
      // 使用 srcATop 混合模式，使遮罩图像按 alpha 裁剪下方内容
      canvas.drawImageRect(
        sprite,
        Rect.fromLTWH(0, 0, sprite.width.toDouble(), sprite.height.toDouble()),
        rect,
        Paint()..blendMode = BlendMode.srcATop,
      );
    } else {
      // 遮罩精灵缺失：用半透明灰色矩形表示（调试用）
      canvas.drawRect(
        rect.deflate(1),
        Paint()
          ..color = const Color(0x44FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    // 对于 rect-round 类型的遮罩，用圆角矩形近似。
    if (mask.kind == 'rect-round' && mask.radius > 0) {
      final double r = math.min(mask.radius, math.min(rect.width, rect.height) * 0.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        Paint()..color = const Color(0x22FFD700)..style = PaintingStyle.stroke..strokeWidth = 1,
      );
    }
  }

  void _paintText(Canvas canvas, Rect rect, Node node) {
    final TextComp? text = node.text;
    if (text == null || !text.hasContent) return;

    final String raw = _stripRichText(text.raw);
    if (raw.isEmpty) return;

    final double alpha = (_effAlpha(node) * text.colorAlpha).clamp(0.0, 1.0);
    if (alpha <= 0.004) return;

    // ── SDF 图集可用时：逐字符绘制 SDF 纹理 ──
    if (sdfAtlases.isNotEmpty) {
      _paintTextSDF(canvas, rect, node, raw, alpha);
      return;
    }

    // ── 降级：使用 TextPainter + 系统字体 ──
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

  /// SDF 文本渲染：逐字符查找对应图集，在正确位置绘制 SDF 纹理。
  void _paintTextSDF(
    Canvas canvas,
    Rect rect,
    Node node,
    String raw,
    double alpha,
  ) {
    final TextComp? text = node.text;
    if (text == null) return;

    final double fontSize = math.max(6, text.size);
    final Color tint = _parseColor(text.color, alpha);

    // 构建 Unicode → (atlasKey, row, col) 映射
    final Map<int, String> atlasMap = _buildSDFAtlasMap();

    double cursorX = rect.left;
    final double baselineY = rect.bottom - fontSize * 0.85;

    for (int i = 0; i < raw.length; i++) {
      final int codePoint = raw.codeUnitAt(i);

      // 非 CJK 字符：使用系统字体渲染
      if (codePoint < 0x4E00 || codePoint > 0x9FFF) {
        final TextStyle style = TextStyle(
          fontFamily: text.font.isEmpty ? 'RPG_CN' : text.font,
          fontSize: fontSize,
          color: tint,
          height: 1.0,
        );
        final TextPainter tp = TextPainter(
          text: TextSpan(text: raw.substring(i), style: style),
          textDirection: TextDirection.ltr,
        )..layout();

        // 只绘制第一个非 CJK 字符（后续可能被裁剪）
        final double charW = tp.width;
        if (cursorX < rect.right) {
          tp.paint(canvas, Offset(cursorX, baselineY - fontSize));
        }
        cursorX += charW + text.charSpacing;
        break; // 非 CJK 后不再处理 SDF
      }

      final String? atlasKey = atlasMap[codePoint];
      if (atlasKey == null) continue;

      final ui.Image? atlasImage = sdfAtlases[atlasKey];
      if (atlasImage == null) continue;

      // 从文件名提取 Unicode 范围起始码位
      // 从字符映射文件获取该字符在 atlas 中的行列位置
      final int? row = _getCharRow(atlasKey, sdfCharPositions, codePoint);
      final int? col = _getCharCol(atlasKey, sdfCharPositions, codePoint);

      if (row == null || col == null) continue;

      // 计算字符在 atlas 中的源矩形（与生成脚本布局一致：单行，每行最多15个字符）
      final double charSize = fontSize * 1.2; // SDF 渲染尺寸略大于字体大小
      final double atlasW = atlasImage.width.toDouble();
      final double atlasH = atlasImage.height.toDouble();

      // 每个字符单元：64px 渲染大小 + 4px padding = 68px
      const double charUnitSize = 68.0; // CHAR_RENDER_SIZE + CHAR_PADDING

      final double srcX = col * charUnitSize;
      final double srcY = row * charUnitSize;

      // 目标矩形：按字体大小缩放
      final double dstW = math.min(charSize, rect.right - cursorX);
      final double dstH = fontSize;

      if (dstW > 0 && dstH > 0) {
        final Paint p = Paint()
          ..colorFilter = ui.ColorFilter.mode(
            tint,
            ui.BlendMode.srcIn,
          );

        // 计算源矩形（限制在 atlas 边界内）
        final double srcW = math.min(charUnitSize, atlasW - srcX);
        final double srcH = math.min(charUnitSize, atlasH - srcY);

        if (srcW > 0 && srcH > 0) {
          canvas.drawImageRect(
            atlasImage,
            Rect.fromLTWH(srcX, srcY, srcW, srcH),
            Rect.fromLTWH(cursorX, baselineY - fontSize, dstW, dstH),
            p,
          );
        }
      }

      cursorX += dstW + text.charSpacing;
    }
  }

  /// 构建 Unicode → atlasKey 映射。
  Map<int, String> _buildSDFAtlasMap() {
    final Map<int, String> map = {};

    for (final String atlasKey in sdfAtlases.keys) {
      final int? rangeStart = SdfAtlasLoader.extractRangeStart(atlasKey);
      if (rangeStart == null) continue;

      // 每个 atlas 覆盖 10-char 范围
      for (int cp = rangeStart; cp < rangeStart + 10; cp++) {
        map[cp] = atlasKey;
      }
    }

    return map;
  }

  /// 从字符映射 JSON 获取字符在 atlas 中的行号。
  int? _getCharRow(String atlasKey, Map<String, dynamic> charPositions, int codePoint) {
    try {
      // 从文件名提取 Unicode 范围起始码位
      final String rangeStr = atlasKey.substring(
        SdfAtlasLoader.atlasPrefix.length,
        atlasKey.length - SdfAtlasLoader.atlasSuffix.length,
      );

      final Map<String, dynamic>? charData = (charPositions[rangeStr] as Map?)?.cast<String, dynamic>();

      if (charData == null) return null;

      // 查找该字符的精确位置：charData[codePoint.toString()] → [row, col]
      final List<dynamic>? posList = charData[codePoint.toString()] as List?;
      if (posList == null || posList.length < 2) return null;

      return posList[0] as int;
    } catch (_) {
      return null;
    }
  }

  /// 从字符映射 JSON 获取字符在 atlas 中的列号。
  int? _getCharCol(String atlasKey, Map<String, dynamic> charPositions, int codePoint) {
    try {
      // 从文件名提取 Unicode 范围起始码位
      final String rangeStr = atlasKey.substring(
        SdfAtlasLoader.atlasPrefix.length,
        atlasKey.length - SdfAtlasLoader.atlasSuffix.length,
      );

      final Map<String, dynamic>? charData = (charPositions[rangeStr] as Map?)?.cast<String, dynamic>();

      if (charData == null) return null;

      // 查找该字符的精确位置：charData[codePoint.toString()] → [row, col]
      final List<dynamic>? posList = charData[codePoint.toString()] as List?;
      if (posList == null || posList.length < 2) return null;

      return posList[1] as int;
    } catch (_) {
      return null;
    }
  }

  /// 结构视图：按节点类型着色描边，让没有素材时也能读出布局。
  /// 添加：组件标签（img/text/spine/unknown）、尺寸标注、节点类型角标。
  /// 新增：缺失素材的节点用虚线外框标记。
  void _paintWire(Canvas canvas, Rect rect, Node node) {
    if (rect.width < 1 || rect.height < 1) return;

    final bool isText = node.text != null && node.text!.hasContent;
    final bool isImg = node.img != null && !(node.img!.isPlaceholder);
    final String compType;
    if (isText) {
      compType = 'txt';
    } else if (isImg) {
      compType = node.img!.file.endsWith('.json') ? 'spine' : 'img';
    } else {
      compType = node.mask != null ? 'mask' : 'unk';
    }

    final Color color;
    switch (compType) {
      case 'txt':
        color = const Color(0xFF7FE3A0); // 绿色 = 文本
        break;
      case 'img':
        color = const Color(0xFF5AA9E6); // 蓝色 = 贴图
        break;
      case 'spine':
        color = const Color(0xFFD4A0E6); // 紫色 = Spine 动画
        break;
      case 'mask':
        color = const Color(0xFFE6C85A); // 黄色 = 遮罩
        break;
      default:
        color = const Color(0x99E0A34A); // 橙色 = 未知
    }
    final double a = _effAlpha(node);

    // 半透明填充
    canvas.drawRect(
      rect,
      Paint()..color = Color.fromRGBO(
          (color.r * 255).round(), (color.g * 255).round(),
          (color.b * 255).round(), 0.10 * a),
    );
    // 描边
    canvas.drawRect(
      rect,
      Paint()
        ..color = Color.fromRGBO(
            (color.r * 255).round(), (color.g * 255).round(),
            (color.b * 255).round(), 0.55 * a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // 缺失素材的节点：用红色虚线外框标记（占位贴图或无素材）。
    final bool hasRealTexture = node.img != null &&
        !node.img!.isPlaceholder &&
        imageCache[node.img!.file] != null;
    final bool isTextOnly = !hasRealTexture && (isText || compType == 'unk');
    if (isTextOnly && rect.width > 4 && rect.height > 4) {
      _drawDashedRect(canvas, rect.deflate(-2), const Color(0x88FF6B6B));
    }

    // 组件标签：左上角小字标注类型 + 节点ID + 内容预览
    if (rect.width > 30 && rect.height > 15) {
      final TextStyle labelStyle = TextStyle(
        fontFamily: 'RPG_CN',
        fontSize: math.min(10, rect.height * 0.25),
        color: Color.fromRGBO(
            (color.r * 255).round(), (color.g * 255).round(),
            (color.b * 255).round(), 0.85 * a),
      );

      // 组件类型标签（左上角）
      final TextPainter tp = TextPainter(
        text: TextSpan(text: compType, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.left + 2, rect.top + 2));

      // 节点ID（类型标签下方）
      final String nodeId = node.id;
      if (rect.width > 60 && rect.height > 30) {
        final TextStyle idStyle = labelStyle.copyWith(
          fontSize: math.min(8, rect.height * 0.15),
          color: Color.fromRGBO(200, 210, 230, (0.6 * a).clamp(0.0, 1.0)),
        );
        final TextPainter idTp = TextPainter(
          text: TextSpan(text: nodeId, style: idStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        idTp.paint(canvas, Offset(rect.left + 2, rect.top + 2 + tp.height + 1));

        // 内容预览：文本节点显示前10个字符，图片节点显示文件名
        if (rect.width > 80 && rect.height > 40) {
          String? preview;
          if (isText && node.text != null) {
            final String raw = _stripRichText(node.text!.raw);
            preview = raw.length > 12 ? '${raw.substring(0, 12)}…' : raw;
          } else if (node.img != null && node.img!.file.isNotEmpty) {
            final String fname = node.img!.file.split('/').last;
            preview = fname.length > 18 ? '${fname.substring(0, 18)}…' : fname;
          }
          if (preview != null) {
            final TextStyle previewStyle = labelStyle.copyWith(
              fontSize: math.min(7, rect.height * 0.12),
              color: Color.fromRGBO(160, 175, 200, (0.4 * a).clamp(0.0, 1.0)),
            );
            final TextPainter previewTp = TextPainter(
              text: TextSpan(text: preview, style: previewStyle),
              textDirection: TextDirection.ltr,
            )..layout();
            previewTp.paint(
              canvas,
              Offset(rect.left + 2, rect.top + 2 + tp.height + idTp.height + 3),
            );
          }
        }

        // 尺寸标注：右下角
        if (rect.width > 50 && rect.height > 25) {
          final String dims = '${rect.width.toInt()}×${rect.height.toInt()}';
          final TextPainter dp = TextPainter(
            text: TextSpan(text: dims, style: labelStyle.copyWith(color: Color.fromRGBO(127, 138, 163, (0.5 * a).clamp(0.0, 1.0)))),
            textDirection: TextDirection.ltr,
          )..layout();
          dp.paint(canvas, Offset(rect.right - dp.width - 2, rect.bottom - dp.height - 2));
        }
      }
    }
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

  /// 手动画虚线矩形（Flutter Paint 无 strokeDashArray）。
  void _drawDashedRect(Canvas canvas, Rect rect, Color color) {
    const double dash = 5.0;
    const double gap = 3.0;
    final Paint p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // 上边
    double x = rect.left;
    while (x < rect.right) {
      final double end = math.min(x + dash, rect.right);
      canvas.drawLine(Offset(x, rect.top), Offset(end, rect.top), p);
      x = end + gap;
    }
    // 右边
    double y = rect.top;
    while (y < rect.bottom) {
      final double end = math.min(y + dash, rect.bottom);
      canvas.drawLine(Offset(rect.right, y), Offset(rect.right, end), p);
      y = end + gap;
    }
    // 下边
    x = rect.right;
    while (x > rect.left) {
      final double end = math.max(x - dash, rect.left);
      canvas.drawLine(Offset(x, rect.bottom), Offset(end, rect.bottom), p);
      x = end - gap;
    }
    // 左边
    y = rect.bottom;
    while (y > rect.top) {
      final double end = math.max(y - dash, rect.top);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.left, end), p);
      y = end - gap;
    }
  }

  /// 渲染布局计算结果（LayoutGroup / ContentSizeFitter 等）。
  void _paintLayoutBoxes(Canvas canvas, Rect nodeRect) {
    if (layoutBoxes.isEmpty) return;

    for (final Box box in layoutBoxes) {
      if (box.isEmpty || box.w <= 0 || box.h <= 0) continue;
      final Rect r = Rect.fromLTWH(box.l, box.t, box.w, box.h);
      // 用虚线框标注布局计算结果（青色）
      _drawDashedRect(canvas, r, const Color(0x8887CEEB));
    }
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
      old.sdfAtlases != sdfAtlases ||
      old.sdfCharPositions != sdfCharPositions ||
      old.layoutBoxes != layoutBoxes ||
      old.debugBoxes != debugBoxes ||
      old.showText != showText ||
      old.wireframe != wireframe ||
      old.showRoot != showRoot;
}