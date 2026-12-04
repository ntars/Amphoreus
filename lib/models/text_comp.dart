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

  /// 获取纯文本（不含富文本标签）。
  String get plainText => raw.replaceAll(RegExp(r'<[^>]{1,40}>'), '');

  /// 判断是否有富文本标签。
  bool get hasRichTags => raw.contains('<');

  /// 获取所有富文本标签。
  List<String> get richTags => RegExp(r'<[^>]{1,40}>').allMatches(raw).map((m) => m.group(0)!).toList();

  /// 获取文本长度（纯文本）。
  int get textLength => plainText.length;

  /// 获取字符数（纯文本）。
  int get charCount => plainText.isEmpty ? 0 : plainText.runes.length;

  /// 获取首选宽度。
  double get preferredWidth => preferred.isEmpty ? 0 : preferred[0];

  /// 获取首选高度。
  double get preferredHeight => preferred.isEmpty ? 0 : (preferred.length > 1 ? preferred[1] : preferred[0]);

  /// 获取首选尺寸。
  List<double> get preferredSize => preferred.isEmpty ? <double>[0, 0] : (preferred.length == 1) ? <double>[preferred[0], preferred[0]] : preferred;

  /// 判断是否有逐字几何（quads 非空）。
  bool get hasQuads => quads.isNotEmpty;

  /// 获取所有四边形数量。
  int get quadCount => quads.length;

  /// 获取所有字段名。
  Set<String> get fieldNames => {
        'raw', 'key', 'font', 'size', 'color', 'colorAlpha', 'align',
        'lineSpacing', 'charSpacing', 'preferred', 'quads',
      };

  /// 获取所有非空字段名。
  Set<String> get nonEmptyFields => {
        if (raw.isNotEmpty) 'raw',
        if (key.isNotEmpty) 'key',
        if (font.isNotEmpty) 'font',
        if (size > 0) 'size',
        if (color.isNotEmpty) 'color',
        if (colorAlpha > 0 && colorAlpha < 1) 'colorAlpha',
        if (align.isNotEmpty) 'align',
        if (lineSpacing > 0) 'lineSpacing',
        if (charSpacing != 0) 'charSpacing',
        if (preferred.isNotEmpty) 'preferred',
        if (quads.isNotEmpty) 'quads',
      };

  /// 获取字段总数。
  int get fieldCount => fieldNames.length;

  /// 判断是否为空文本组件（所有字段都为默认值）。
  bool get isEmpty => raw.isEmpty && key.isEmpty && font.isEmpty && size <= 0 && color.isEmpty && colorAlpha <= 0 && align.isEmpty;

  /// 获取对齐方式描述。
  String get alignDescription {
    final a = align.toLowerCase();
    if (a.contains('center')) return '居中对齐';
    if (a.contains('right')) return '右对齐';
    return '左对齐';
  }

  /// 获取字体名称。
  String get fontName => font.isEmpty ? 'RPG_CN' : font;

  /// 获取颜色十六进制字符串。
  String get colorHex => color.isEmpty ? '#FFFFFF' : (color.startsWith('#') ? color : '#$color');

  /// 获取颜色 alpha 值（0-1）。
  double get colorAlphaValue => colorAlpha.clamp(0.0, 1.0);

  /// 获取行间距描述。
  String get lineSpacingDescription => lineSpacing <= 0 ? '默认' : '${lineSpacing.toStringAsFixed(1)}px';

  /// 获取字符间距描述。
  String get charSpacingDescription => charSpacing == 0 ? '默认' : '${charSpacing.toStringAsFixed(1)}px';

  /// 获取文本尺寸描述。
  String get sizeDescription => '${size.toStringAsFixed(1)}px';

  /// 获取文本完整描述。
  String get description {
    final parts = <String>[];
    if (hasContent) parts.add('text="${plainText.substring(0, plainText.length > 20 ? 20 : plainText.length)}${plainText.length > 20 ? '...' : ''}"');
    if (key.isNotEmpty) parts.add('key="$key"');
    if (font.isNotEmpty) parts.add('font="$fontName"');
    parts.add('size=$sizeDescription');
    parts.add('align=$alignDescription');
    return 'TextComp(${parts.join(', ')})';
  }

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
