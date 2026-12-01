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
