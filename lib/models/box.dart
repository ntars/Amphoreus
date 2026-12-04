import 'box_json.dart';

/// 轴对齐矩形（Unity 的 `l/t/w/h` 语义：左上原点，y 向下）。
///
/// 不可变；所有变换返回新实例。`abs` 与 `box` 都用这一个类型。
class Box {
  const Box(this.l, this.t, this.w, this.h);

  factory Box.fromJson(Map<String, dynamic> json) => Box(
        numAt(json, 'l'),
        numAt(json, 't'),
        numAt(json, 'w'),
        numAt(json, 'h'),
      );

  /// 空盒，用于「无几何」的场合（不会出现在合法 dump 里）。
  static const Box zero = Box(0, 0, 0, 0);

  final double l;
  final double t;
  final double w;
  final double h;

  double get right => l + w;
  double get bottom => t + h;
  bool get isEmpty => w <= 0 || h <= 0;

  /// 交点盒；不相交时返回 [zero]。
  Box intersect(Box other) {
    final double left = l > other.l ? l : other.l;
    final double top = t > other.t ? t : other.t;
    final double r = right < other.right ? right : other.right;
    final double b = bottom < other.bottom ? bottom : other.bottom;
    if (r <= left || b <= top) return zero;
    return Box(left, top, r - left, b - top);
  }

  bool contains(double x, double y) => x >= l && x < right && y >= t && y < bottom;

  /// 中心点 [cx, cy]。
  List<double> get center => <double>[l + w * 0.5, t + h * 0.5];

  /// 平移后的新 Box（不修改原对象）。
  Box translate(double dx, double dy) => Box(l + dx, t + dy, w, h);

  /// 缩放后的新 Box（以中心为锚点）。
  Box scaleBy(double factor) {
    final double newW = w * factor;
    final double newH = h * factor;
    return Box(l + (w - newW) * 0.5, t + (h - newH) * 0.5, newW, newH);
  }

  /// 并集盒；无交集时返回包含两者的最小外接矩形。
  Box union(Box other) {
    final double left = l < other.l ? l : other.l;
    final double top = t < other.t ? t : other.t;
    final double r = right > other.right ? right : other.right;
    final double b = bottom > other.bottom ? bottom : other.bottom;
    return Box(left, top, r - left, b - top);
  }

  /// 逐分量最大绝对差（几何门禁用）。
  double maxDelta(Box other) {
    double worst = (l - other.l).abs();
    for (final double delta in <double>[
      (t - other.t).abs(),
      (w - other.w).abs(),
      (h - other.h).abs(),
    ]) {
      if (delta > worst) worst = delta;
    }
    return worst;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{'l': l, 't': t, 'w': w, 'h': h};

  @override
  bool operator ==(Object other) =>
      other is Box && other.l == l && other.t == t && other.w == w && other.h == h;

  @override
  int get hashCode => Object.hash(l, t, w, h);

  @override
  String toString() => 'Box($l, $t, $w, $h)';
}
