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
}
