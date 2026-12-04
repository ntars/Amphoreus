import 'box_json.dart';

/// Image 组件（Unity `Image`）。
///
/// `mode` 四值：`simple` / `sliced` / `tiled` / `filled`。`slice` 是九宫格边距
/// （l/b/r/t 顺序，与 Unity 一致）。`tint` 是着色模式字符串，`color` 是十六进制
/// `#rrggbb`，最终 alpha = `colorAlpha`。
class ImageComp {
  const ImageComp({
    required this.src,
    required this.sprite,
    required this.file,
    required this.resolved,
    required this.mode,
    required this.fill,
    required this.fillAmount,
    required this.slice,
    required this.tint,
    required this.size,
    required this.color,
    required this.colorAlpha,
    required this.aspect,
    required this.raycast,
    required this.material,
  });

  factory ImageComp.fromJson(Map<String, dynamic> json) => ImageComp(
        src: strOrEmpty(json, 'src'),
        sprite: strOrEmpty(json, 'sprite'),
        file: strOrEmpty(json, 'file'),
        resolved: boolOrFalse(json, 'resolved'),
        mode: strOrEmpty(json, 'mode'),
        fill: strOrNull(json, 'fill'),
        fillAmount: numOr(json, 'fillAmount', 1),
        slice: numListOrEmpty(json, 'slice'),
        tint: strOrEmpty(json, 'tint'),
        size: numListOrEmpty(json, 'size'),
        color: strOrEmpty(json, 'color'),
        colorAlpha: numOr(json, 'colorAlpha', 1),
        aspect: strOrEmpty(json, 'aspect'),
        raycast: boolOrFalse(json, 'raycast'),
        material: strOrEmpty(json, 'material'),
      );

  final String src;
  final String sprite;
  final String file;
  final bool resolved;
  final String mode;
  final String? fill;
  final double fillAmount;
  final List<double> slice;
  final String tint;
  final List<double> size;
  final String color;
  final double colorAlpha;
  final String aspect;
  final bool raycast;
  final String material;

  /// 字段全空：Unity 里挂了 Image 组件但没赋 sprite（通常被禁用）。
  /// 渲染层必须跳过并记录原因，不许静默画成透明方块。
  bool get isPlaceholder => src.isEmpty && sprite.isEmpty && file.isEmpty;

  bool get isSliced => mode == 'sliced';
  bool get isFilled => mode == 'filled';

  /// 九宫格边距，顺序 l/b/r/t（Unity `RectOffset`）。
  List<double> get sliceInsets => slice;

  /// 获取九宫格边距的左值。
  double get sliceLeft => slice.isEmpty ? 0 : slice[0];

  /// 获取九宫格边距的下值。
  double get sliceBottom => slice.length > 1 ? slice[1] : (slice.isNotEmpty ? slice[0] : 0);

  /// 获取九宫格边距的右值。
  double get sliceRight => slice.length > 2 ? slice[2] : (slice.isNotEmpty ? slice[0] : 0);

  /// 获取九宫格边距的上值。
  double get sliceTop => slice.length > 3 ? slice[3] : (slice.isNotEmpty ? slice[0] : 0);

  /// 判断九宫格是否有效（四个边距都有值）。
  bool get hasValidSlices => slice.length >= 4;

  /// 获取填充方向。
  String get fillDirection {
    if (fill == null) return 'none';
    final f = fill!.toLowerCase();
    if (f.contains('horizontal')) return '水平';
    if (f.contains('vertical')) return '垂直';
    if (f.contains('radial')) return '径向';
    return f;
  }

  /// 获取填充量（0-1）。
  double get fillAmountValue => fillAmount.clamp(0.0, 1.0);

  /// 获取着色模式描述。
  String get tintDescription {
    if (tint.isEmpty) return '无着色';
    final t = tint.toLowerCase();
    if (t.contains('multiply')) return '乘色';
    if (t.contains('additive')) return '加色';
    if (t.contains('replace')) return '替换';
    return t;
  }

  /// 获取颜色十六进制字符串。
  String get colorHex => color.isEmpty ? '#FFFFFF' : (color.startsWith('#') ? color : '#$color');

  /// 获取颜色 alpha 值（0-1）。
  double get colorAlphaValue => colorAlpha.clamp(0.0, 1.0);

  /// 获取尺寸。
  List<double> get sizeValue => size.isEmpty ? <double>[0, 0] : (size.length == 1) ? <double>[size[0], size[0]] : size;

  /// 获取宽度。
  double get width => size.isEmpty ? 0 : size[0];

  /// 获取高度。
  double get height => size.isEmpty ? 0 : (size.length > 1 ? size[1] : size[0]);

  /// 获取宽高比。
  double get aspectRatio => width <= 0 ? 1 : (height <= 0 ? 1 : width / height);

  /// 获取所有字段名。
  Set<String> get fieldNames => {
        'src', 'sprite', 'file', 'resolved', 'mode', 'fill', 'fillAmount',
        'slice', 'tint', 'size', 'color', 'colorAlpha', 'aspect', 'raycast', 'material',
      };

  /// 获取所有非空字段名。
  Set<String> get nonEmptyFields => {
        if (src.isNotEmpty) 'src',
        if (sprite.isNotEmpty) 'sprite',
        if (file.isNotEmpty) 'file',
        if (resolved) 'resolved',
        if (mode.isNotEmpty) 'mode',
        if (fill != null && fill!.isNotEmpty) 'fill',
        if (fillAmount > 0 && fillAmount < 1) 'fillAmount',
        if (slice.isNotEmpty) 'slice',
        if (tint.isNotEmpty) 'tint',
        if (size.isNotEmpty) 'size',
        if (color.isNotEmpty) 'color',
        if (colorAlpha > 0 && colorAlpha < 1) 'colorAlpha',
        if (aspect.isNotEmpty) 'aspect',
        if (raycast) 'raycast',
        if (material.isNotEmpty) 'material',
      };

  /// 获取字段总数。
  int get fieldCount => fieldNames.length;

  /// 判断是否为空 Image 组件（所有字段都为默认值）。
  bool get isEmpty => src.isEmpty && sprite.isEmpty && file.isEmpty && mode.isEmpty && (fill == null || fill!.isEmpty) && slice.isEmpty && tint.isEmpty && size.isEmpty && color.isEmpty && material.isEmpty;

  /// 获取 Image 完整描述。
  String get description {
    final parts = <String>[];
    if (isPlaceholder) {
      parts.add('placeholder');
    } else {
      if (src.isNotEmpty) {
        parts.add('src="$src"');
      }
      if (sprite.isNotEmpty) {
        parts.add('sprite="$sprite"');
      }
      if (file.isNotEmpty) {
        parts.add('file="$file"');
      }
    }
    if (mode.isNotEmpty) parts.add('mode=$mode');
    if (isSliced && hasValidSlices) parts.add('sliced(${sliceInsets.join(',')})');
    if (isFilled) parts.add('filled($fillDirection, ${fillAmountValue.toStringAsFixed(2)})');
    if (color.isNotEmpty) parts.add('color=$colorHex');
    return 'ImageComp(${parts.join(', ')})';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'src': src,
        'sprite': sprite,
        'file': file,
        'resolved': resolved,
        'mode': mode,
        'fill': fill,
        'fillAmount': fillAmount,
        'slice': slice,
        'tint': tint,
        'size': size,
        'color': color,
        'colorAlpha': colorAlpha,
        'aspect': aspect,
        'raycast': raycast,
        'material': material,
      };
}
