// page_flip —— M3 渲染层翻书动画（T-M3-05）。
//
// 用于 bookletCover → bookletPage 状态切换时的翻书效果。
// 纯 Dart/Flutter 实现，不依赖官方 Spine 运行时。

import 'dart:math' as math;

/// 翻书动画状态。
enum PageFlipState { idle, flipping, finished }

/// 翻书方向。
enum FlipDirection { leftToRight, rightToLeft }

/// 单页翻书动画数据。
class PageFlipData {
  const PageFlipData({
    required this.progress, // 0.0 → 1.0
    required this.angle,   // 当前旋转角度（度）
    required this.offsetX, // X 轴偏移
    required this.offsetY, // Y 轴偏移
    required this.scaleX,  // X 缩放（模拟透视）
    required this.scaleY,  // Y 缩放
    required this.zIndex,  // Z 轴层级（用于遮挡关系）
  });

  final double progress;
  final double angle;
  final double offsetX;
  final double offsetY;
  final double scaleX;
  final double scaleY;
  final int zIndex;

  /// 创建初始状态（封面）。
  factory PageFlipData.initial({required FlipDirection direction}) {
    return PageFlipData(
      progress: 0.0,
      angle: direction == FlipDirection.leftToRight ? 0 : 180,
      offsetX: 0,
      offsetY: 0,
      scaleX: 1.0,
      scaleY: 1.0,
      zIndex: 0,
    );
  }

  /// 创建最终状态（内页）。
  factory PageFlipData.finalState({required FlipDirection direction}) {
    return PageFlipData(
      progress: 1.0,
      angle: direction == FlipDirection.leftToRight ? 180 : 0,
      offsetX: direction == FlipDirection.leftToRight ? -960 : 960,
      offsetY: 0,
      scaleX: -1.0, // 翻转后镜像
      scaleY: 1.0,
      zIndex: 1,
    );
  }

  /// 根据进度插值计算当前帧数据。
  factory PageFlipData.interpolate({
    required PageFlipData start,
    required PageFlipData end,
    required double progress,
  }) {
    // 使用 easeInOutCubic 曲线模拟真实翻书速度变化
    final double eased = _easeInOutCubic(progress);

    return PageFlipData(
      progress: progress,
      angle: start.angle + (end.angle - start.angle) * eased,
      offsetX: start.offsetX + (end.offsetX - start.offsetX) * eased,
      offsetY: start.offsetY + (end.offsetY - start.offsetY) * eased,
      scaleX: start.scaleX + (end.scaleX - start.scaleX) * eased,
      scaleY: start.scaleY + (end.scaleY - start.scaleY) * eased,
      zIndex: progress < 0.5 ? start.zIndex : end.zIndex,
    );
  }

  static double _easeInOutCubic(double t) {
    return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }

  Map<String, dynamic> toJson() => {
        'progress': progress,
        'angle': angle,
        'offsetX': offsetX,
        'offsetY': offsetY,
        'scaleX': scaleX,
        'scaleY': scaleY,
        'zIndex': zIndex,
      };

  @override
  String toString() => 'PageFlipData(progress: $progress, angle: ${angle.toStringAsFixed(1)}°)';
}

/// 翻书动画控制器。
class PageFlipController {
  PageFlipController({
    required this.duration, // 动画持续时间（毫秒）
    required this.direction,
  });

  final int duration;
  final FlipDirection direction;

  PageFlipState state = PageFlipState.idle;
  PageFlipData? currentFrame;
  DateTime? startTime;

  /// 启动翻书动画。
  void start() {
    state = PageFlipState.flipping;
    startTime = DateTime.now();
    currentFrame = PageFlipData.initial(direction: direction);
  }

  /// 更新动画帧（返回当前帧数据，null 表示未开始或已结束）。
  PageFlipData? update() {
    if (state != PageFlipState.flipping || startTime == null) return currentFrame;

    final Duration elapsed = DateTime.now().difference(startTime!);
    final double progress = (elapsed.inMilliseconds / duration).clamp(0.0, 1.0);

    if (progress >= 1.0) {
      state = PageFlipState.finished;
      currentFrame = PageFlipData.finalState(direction: direction);
      return currentFrame;
    }

    final PageFlipData start = PageFlipData.initial(direction: direction);
    final PageFlipData end = PageFlipData.finalState(direction: direction);
    currentFrame = PageFlipData.interpolate(
      start: start,
      end: end,
      progress: progress,
    );
    return currentFrame;
  }

  /// 重置控制器。
  void reset() {
    state = PageFlipState.idle;
    currentFrame = null;
    startTime = null;
  }

  /// 判断动画是否正在进行。
  bool get isAnimating => state == PageFlipState.flipping;

  /// 判断动画是否已完成。
  bool get isFinished => state == PageFlipState.finished;

  /// 获取当前进度（0.0 → 1.0）。
  double get progress => currentFrame?.progress ?? 0.0;
}
