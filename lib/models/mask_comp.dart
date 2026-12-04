import 'box_json.dart';

/// 遮罩组件（Unity `Mask` / `RectMask2D` / `SpriteMask`）。
///
/// dump 把遮罩信息平铺在节点上（`mask` 为 kind 字符串，其余为同名字段），
/// 这里收敛成一个不可变对象，避免渲染层到处读平铺键。
class MaskComp {
  const MaskComp({
    required this.kind,
    required this.type,
    required this.reverse,
    required this.smoothReverse,
    required this.smooth,
    required this.radius,
    required this.sprite,
    required this.show,
  });

  /// 从节点 JSON 的平铺字段构建；`kind` 为空表示没有遮罩。
  static MaskComp? fromNodeJson(Map<String, dynamic> json) {
    final String? kind = strOrNull(json, 'mask');
    if (kind == null) return null;
    return MaskComp(
      kind: kind,
      type: strOrNull(json, 'maskType'),
      reverse: json['reverseMask'] == true,
      smoothReverse: json['smoothMaskReverse'] == true,
      smooth: json['smoothMask'] is num ? (json['smoothMask'] as num).toDouble() : null,
      radius: json['maskRadius'] is num ? (json['maskRadius'] as num).toDouble() : 0,
      sprite: strOrNull(json, 'maskSprite'),
      show: json['maskShow'] != false,
    );
  }

  /// `rect` / `circle` / `sprite` / `smooth` 等（来自 dump 的 `mask` 字段）。
  final String kind;

  /// Unity `MaskType`：`Sprite` / `Rect` 等；可空。
  final String? type;
  final bool reverse;
  final bool smoothReverse;

  /// 只对 `smooth` 有值。
  final double? smooth;

  /// 圆角半径（`circle` / `smooth` 用）。
  final double radius;
  final String? sprite;
  final bool show;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'kind': kind,
        'type': type,
        'reverse': reverse,
        'smoothReverse': smoothReverse,
        'smooth': smooth,
        'radius': radius,
        'sprite': sprite,
        'show': show,
      };

  /// 判断是否为 rect 类型遮罩。
  bool get isRect => kind == 'rect';

  /// 判断是否为 circle 类型遮罩。
  bool get isCircle => kind == 'circle';

  /// 判断是否为 sprite 类型遮罩。
  bool get isSprite => kind == 'sprite';

  /// 判断是否为 smooth 类型遮罩。
  bool get isSmooth => kind == 'smooth';

  /// 判断是否有圆角半径（circle/smooth 用）。
  bool get hasRadius => radius > 0;

  /// 判断是否反向遮罩。
  bool get isReverse => reverse || smoothReverse;

  /// 判断是否可见（show != false）。
  bool get isVisible => show;

  /// 获取遮罩类型描述。
  String get typeDescription {
    if (isRect) return '矩形遮罩';
    if (isCircle) return '圆形遮罩（半径=$radius）';
    if (isSprite) return '精灵遮罩（sprite=$sprite）';
    if (isSmooth) return '平滑遮罩（smooth=$smooth, radius=$radius）';
    return '未知类型: $kind';
  }

  /// 判断是否为有效遮罩（有 kind）。
  bool get isValid => kind.isNotEmpty;

  /// 获取所有字段名。
  Set<String> get fieldNames => {
        'kind', 'type', 'reverse', 'smoothReverse', 'smooth', 'radius', 'sprite', 'show',
      };

  /// 获取所有非空字段名。
  Set<String> get nonEmptyFields => {
        if (kind.isNotEmpty) 'kind',
        if (type != null && type!.isNotEmpty) 'type',
        if (reverse) 'reverse',
        if (smoothReverse) 'smoothReverse',
        if (smooth != null) 'smooth',
        if (radius > 0) 'radius',
        if (sprite != null && sprite!.isNotEmpty) 'sprite',
        if (show) 'show',
      };

  /// 获取所有非默认值字段名。
  Set<String> get nonDefaultFields => {
        if (kind.isNotEmpty && kind != 'rect') 'kind',
        if (type != null) 'type',
        if (reverse) 'reverse',
        if (smoothReverse) 'smoothReverse',
        if (smooth != null) 'smooth',
        if (radius > 0) 'radius',
        if (sprite != null && sprite!.isNotEmpty) 'sprite',
        if (!show) 'show',
      };

  /// 获取字段总数。
  int get fieldCount => fieldNames.length;

  /// 判断是否为空遮罩（所有字段都为默认值）。
  bool get isEmpty => kind.isEmpty && type == null && !reverse && !smoothReverse && smooth == null && radius <= 0 && (sprite == null || sprite!.isEmpty) && !show;
}
