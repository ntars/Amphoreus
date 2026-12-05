/// Unity `CanvasScaler` 配置，来自十态 JSON 的 `canvas` 块。
///
/// ## 为什么这个类现在才出现
///
/// 十态 JSON 从第一天就带 `canvas` 块：
/// `{name: UIRoot, renderMode: ScreenSpaceCamera, scaleFactor: 1,
///   refW: 1920, refH: 1080, match: 0.5, scalerMode: ScaleWithScreenSize}`
///
/// 但 `lib/` 里**没有任何代码读它**——`Stage.refW` / `Stage.refH` /
/// `Stage.match` 是三个 `static const` 硬编码成 1920 / 1080 / 0.5。
///
/// 值恰好相同，所以看不出问题。可这是**静默一致**：哪天某个态用了别的
/// 参考分辨率（或官方改版），代码不会跟着变，也不会有任何警告，
/// 只会画错。材质那条线就是被同样的「数据有、代码不读」骗了整整几轮。
///
/// 现在把数据接进来：`Stage` 用当前态的 `canvas` 做缩放，
/// `gate_canvas` 保证十态的这个块与代码默认值一致且真的被读取。
library;

import 'dart:math' as math;

/// Unity `CanvasScaler.ScreenMatchMode`。
enum ScreenMatchMode {
  /// `MatchWidthOrHeight`（`match` 参与插值）。
  matchWidthOrHeight,

  /// `Expand`：取两者较大，保证内容全部可见。
  expand,

  /// `Shrink`：取两者较小。
  shrink,
}

/// `RenderMode`。
enum CanvasRenderMode {
  screenSpaceOverlay,
  screenSpaceCamera,
  worldSpace,
}

class CanvasComp {
  const CanvasComp({
    required this.name,
    required this.renderMode,
    required this.scaleFactor,
    required this.refW,
    required this.refH,
    required this.match,
    required this.scalerMode,
  });

  /// Canvas 对象名（十态全部是 `UIRoot`）。
  final String name;
  final CanvasRenderMode renderMode;
  final double scaleFactor;
  final double refW;
  final double refH;

  /// `0` = 只按宽度、`1` = 只按高度、`0.5` = 几何平均（Unity 的对数插值）。
  final double match;
  final ScreenMatchMode scalerMode;

  /// 兜底：数据缺失时用 1920×1080 / match 0.5。
  ///
  /// **只在解析失败时用**。正常情况下 `fromJson` 一定给出真值，
  /// 因为十态 JSON 都带 `canvas` 块。
  static const CanvasComp fallback = CanvasComp(
    name: 'UIRoot',
    renderMode: CanvasRenderMode.screenSpaceCamera,
    scaleFactor: 1,
    refW: 1920,
    refH: 1080,
    match: 0.5,
    scalerMode: ScreenMatchMode.matchWidthOrHeight,
  );

  static CanvasRenderMode _renderMode(String s) => switch (s) {
        'ScreenSpaceOverlay' => CanvasRenderMode.screenSpaceOverlay,
        'WorldSpace' => CanvasRenderMode.worldSpace,
        _ => CanvasRenderMode.screenSpaceCamera,
      };

  static ScreenMatchMode _matchMode(String s) => switch (s) {
        'Expand' => ScreenMatchMode.expand,
        'Shrink' => ScreenMatchMode.shrink,
        _ => ScreenMatchMode.matchWidthOrHeight,
      };

  static double _d(Object? v, double fallback) =>
      v is num && v.isFinite ? v.toDouble() : fallback;

  /// 解析 `canvas` 块。缺失字段用 [fallback] 对应值——不猜 0。
  factory CanvasComp.fromJson(Map<String, Object?> json) {
    return CanvasComp(
      name: (json['name'] as String?) ?? fallback.name,
      renderMode: _renderMode((json['renderMode'] as String?) ?? ''),
      scaleFactor: _d(json['scaleFactor'], fallback.scaleFactor),
      refW: _d(json['refW'], fallback.refW),
      refH: _d(json['refH'], fallback.refH),
      match: _d(json['match'], fallback.match),
      scalerMode: _matchMode((json['scalerMode'] as String?) ?? ''),
    );
  }

  /// Unity `CanvasScaler.HandleScaleWithScreenSize` 的缩放比。
  ///
  /// 官方实现：
  ///   `logWidth = log2(screenW / refW)`、`logHeight = log2(screenH / refH)`，
  ///   `logWeighted = lerp(logWidth, logHeight, match)`，`scale = 2^logWeighted`。
  ///
  /// 等价写法 `pow(w/refW, 1-match) * pow(h/refH, match)`；`match=0.5` 时
  /// 就是 `sqrt(w/refW) * sqrt(h/refH)`——与 `Stage` 原注释的公式一致，
  /// 所以把硬编码换成读数据**不会改变现有像素**（`gate_pixel` diff 应为 0）。
  ///
  /// 用 `dart:math` 而不是手写展开：手写 `pow/ln/exp` 会引入末位误差，
  /// 在 1e-3 量级的缩放下足以让 `tolerance=0` 的像素比对翻红。
  double scaleFor(double screenW, double screenH) {
    if (screenW <= 0 || screenH <= 0) return 1;
    if (refW <= 0 || refH <= 0) return 1;
    return switch (scalerMode) {
      ScreenMatchMode.expand =>
        math.max(screenW / refW, screenH / refH),
      ScreenMatchMode.shrink =>
        math.min(screenW / refW, screenH / refH),
      ScreenMatchMode.matchWidthOrHeight =>
        math.pow(screenW / refW, 1 - match).toDouble() *
            math.pow(screenH / refH, match).toDouble(),
    };
  }

  @override
  String toString() => 'CanvasComp($name, ${refW}x$refH, match=$match, '
      '${scalerMode.name}, ${renderMode.name}, scaleFactor=$scaleFactor)';
}
