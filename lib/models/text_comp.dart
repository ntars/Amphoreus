import 'box_json.dart';

/// Text 组件（Unity `Text`，字体 `RPG_CN`）。
///
/// `quads` 是逐字几何，dump 里多为空数组（富文本按需生成）；有值时由渲染层
/// 直接消费，不在模型层二次排版。
class TextComp {
  const TextComp({
    required this.raw,
    required this.key,
    required this.font,
    required this.size,
    required this.color,
    required this.colorAlpha,
    required this.align,
    required this.lineSpacing,
    required this.charSpacing,
    required this.preferred,
    required this.quads,
  });

  factory TextComp.fromJson(Map<String, dynamic> json) => TextComp(
        raw: strAt(json, 'raw'),
        key: strAt(json, 'key'),
        font: strAt(json, 'font'),
        size: numAt(json, 'size'),
        color: strAt(json, 'color'),
        colorAlpha: numAt(json, 'colorAlpha'),
        align: strAt(json, 'align'),
        lineSpacing: numAt(json, 'lineSpacing'),
        charSpacing: numAt(json, 'charSpacing'),
        preferred: numListAt(json, 'preferred'),
        quads: (json['quads'] as List<dynamic>?) ?? const <dynamic>[],
      );

  /// 原文（含 Unity 富文本标签前的内容，渲染层负责清洗）。
  final String raw;

  /// i18n 键；空串表示没有键，直接用 [raw]。
  final String key;
  final String font;
  final double size;
  final String color;
  final double colorAlpha;

  /// `upperLeft` / `middleCenter` / `lowerRight` 等 Unity 九宫格对齐名。
  final String align;
  final double lineSpacing;
  final double charSpacing;

  /// 首选尺寸 `[w, h]`（Unity `preferredWidth/Height`）。
  final List<double> preferred;

  /// 逐字四边形；空数组表示由渲染层按字体度量生成。
  final List<dynamic> quads;

  bool get hasContent => raw.isNotEmpty || key.isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'raw': raw,
        'key': key,
        'font': font,
        'size': size,
        'color': color,
        'colorAlpha': colorAlpha,
        'align': align,
        'lineSpacing': lineSpacing,
        'charSpacing': charSpacing,
        'preferred': preferred,
        'quads': quads,
      };
}
