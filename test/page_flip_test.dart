import 'package:amphoreus/anim/page_flip.dart';
import 'package:flutter_test/flutter_test.dart';

/// 翻书动画测试（手册 T-M3-05）。
void main() {
  test('PageFlipData.initial 生成正确的初始状态', () {
    final PageFlipData start = PageFlipData.initial(
      direction: FlipDirection.leftToRight,
    );
    expect(start.progress, 0.0);
    expect(start.angle, 0.0);
    expect(start.offsetX, 0.0);
    expect(start.offsetY, 0.0);
    expect(start.scaleX, 1.0);
    expect(start.scaleY, 1.0);
    expect(start.zIndex, 0);

    final PageFlipData startRTL = PageFlipData.initial(
      direction: FlipDirection.rightToLeft,
    );
    expect(startRTL.angle, 180.0);
    // Initial state: offsetX is always 0 for both directions (finalState handles the offset)
    expect(startRTL.offsetX, 0.0);
  });

  test('PageFlipData.finalState 生成正确的结束状态', () {
    final PageFlipData end = PageFlipData.finalState(
      direction: FlipDirection.leftToRight,
    );
    expect(end.progress, 1.0);
    expect(end.angle, 180.0);
    expect(end.offsetX, -960.0);
    expect(end.scaleX, -1.0); // 翻转后镜像

    final PageFlipData endRTL = PageFlipData.finalState(
      direction: FlipDirection.rightToLeft,
    );
    expect(endRTL.angle, 0.0);
    expect(endRTL.offsetX, 960.0);
  });

  test('PageFlipData.interpolate 正确插值', () {
    final PageFlipData start = PageFlipData.initial(
      direction: FlipDirection.leftToRight,
    );
    final PageFlipData end = PageFlipData.finalState(
      direction: FlipDirection.leftToRight,
    );

    // 中间点（progress = 0.5）
    final PageFlipData mid = PageFlipData.interpolate(
      start: start,
      end: end,
      progress: 0.5,
    );
    expect(mid.progress, 0.5);
    // easeInOutCubic(0.5) = 0.5，所以 angle 应该是 90
    expect(mid.angle, closeTo(90.0, 1.0));

    // progress = 0.25
    final PageFlipData q1 = PageFlipData.interpolate(
      start: start,
      end: end,
      progress: 0.25,
    );
    expect(q1.progress, 0.25);

    // progress = 0.75
    final PageFlipData q3 = PageFlipData.interpolate(
      start: start,
      end: end,
      progress: 0.75,
    );
    expect(q3.progress, 0.75);
  });

  test('PageFlipController 完整生命周期', () {
    final PageFlipController controller = PageFlipController(
      duration: 600,
      direction: FlipDirection.leftToRight,
    );

    // 初始状态
    expect(controller.state, PageFlipState.idle);
    expect(controller.isAnimating, false);
    expect(controller.isFinished, false);

    // 启动动画
    controller.start();
    expect(controller.state, PageFlipState.flipping);
    expect(controller.isAnimating, true);

    // 模拟时间流逝（直接设置 startTime）
    controller.startTime = DateTime.now().subtract(const Duration(milliseconds: 300));
    final PageFlipData? frame = controller.update();
    expect(frame, isNotNull);
    expect(frame!.progress, closeTo(0.5, 0.1)); // 300ms / 600ms = 0.5

    // 模拟动画完成
    controller.startTime = DateTime.now().subtract(const Duration(milliseconds: 700));
    final PageFlipData? finishedFrame = controller.update();
    expect(finishedFrame, isNotNull);
    expect(finishedFrame!.progress, 1.0);
    expect(controller.isFinished, true);

    // 重置
    controller.reset();
    expect(controller.state, PageFlipState.idle);
    expect(controller.isAnimating, false);
    expect(controller.isFinished, false);
  });

  test('PageFlipData.toJson 序列化正确', () {
    final PageFlipData data = PageFlipData(
      progress: 0.75,
      angle: 135.0,
      offsetX: -480.0,
      offsetY: 0.0,
      scaleX: -0.5,
      scaleY: 1.0,
      zIndex: 1,
    );

    final Map<String, dynamic> json = data.toJson();
    expect(json['progress'], 0.75);
    expect(json['angle'], 135.0);
    expect(json['offsetX'], -480.0);
    expect(json['scaleX'], -0.5);
  });

  test('PageFlipController 边界条件：progress >= 1.0', () {
    final PageFlipController controller = PageFlipController(
      duration: 100,
      direction: FlipDirection.leftToRight,
    );

    controller.start();
    // 模拟已过很长时间
    controller.startTime = DateTime.now().subtract(const Duration(milliseconds: 1000));

    final PageFlipData? frame = controller.update();
    expect(frame, isNotNull);
    expect(frame!.progress, 1.0); // 被 clamp 到 1.0
    expect(controller.isFinished, true);
  });

  test('PageFlipController 边界条件：progress < 0', () {
    final PageFlipController controller = PageFlipController(
      duration: 100,
      direction: FlipDirection.leftToRight,
    );

    controller.start();
    // 模拟 startTime 在未来（负时间差）
    controller.startTime = DateTime.now().add(const Duration(milliseconds: 50));

    final PageFlipData? frame = controller.update();
    expect(frame, isNotNull);
    expect(frame!.progress, 0.0); // 被 clamp 到 0.0
    expect(controller.isFinished, false);
  });

  test('PageFlipController 未启动时 update 返回 null', () {
    final PageFlipController controller = PageFlipController(
      duration: 100,
      direction: FlipDirection.leftToRight,
    );

    // 未启动，update 应返回 null（currentFrame 为 null）
    final PageFlipData? frame = controller.update();
    expect(frame, isNull);
  });

  test('PageFlipController 完成后再次 update 返回最终帧', () {
    final PageFlipController controller = PageFlipController(
      duration: 100,
      direction: FlipDirection.leftToRight,
    );

    controller.start();
    // 模拟动画完成
    controller.startTime = DateTime.now().subtract(const Duration(milliseconds: 200));

    // 第一次 update
    final PageFlipData? frame1 = controller.update();
    expect(frame1, isNotNull);

    // 再次 update（动画已完成）
    final PageFlipData? frame2 = controller.update();
    expect(frame2, isNotNull);
    expect(frame2!.progress, 1.0); // 应保持最终状态
  });

  test('rightToLeft 方向的 PageFlipData', () {
    final PageFlipData start = PageFlipData.initial(
      direction: FlipDirection.rightToLeft,
    );
    final PageFlipData end = PageFlipData.finalState(
      direction: FlipDirection.rightToLeft,
    );

    expect(start.angle, 180.0); // RTL 起始角度为 180
    expect(end.angle, 0.0); // RTL 结束角度为 0

    final PageFlipData mid = PageFlipData.interpolate(
      start: start,
      end: end,
      progress: 0.5,
    );
    expect(mid.angle, closeTo(90.0, 1.0)); // 中间角度
    expect(mid.offsetX, closeTo(480.0, 1.0)); // RTL 中间偏移
  });
}
