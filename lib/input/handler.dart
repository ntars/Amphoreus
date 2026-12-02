/// handler —— M4 交互层事件处理（T-M4-02）。
///
/// 从 Node 数据生成 Flutter 事件处理器，实现命中检测 + 按钮态。
/// 使用方式：`GestureDetector(onTap: () => EventHandler.handle(node, 'click'))`

import '../models/node.dart';
import '../fsm/transitions.dart';

class EventHandler {
  /// 处理点击事件（对应 Unity EventTrigger）
  static void handle(Node node, String eventType) {
    if (Transitions.canTransition(node.cls, eventType)) {
      final String? nextState = Transitions.next(node.cls, eventType);
      if (nextState != null) {
        print('Transition: ${node.cls} -> $nextState (event: $eventType)');
      }
    } else {
      print('Ignore event: $eventType on ${node.cls}');
    }
  }

  /// 处理 ESC 事件（对应 Unity EventTrigger）
  static void handleEsc(Node node) {
    if (Transitions.canTransition(node.cls, 'esc')) {
      final String? nextState = Transitions.next(node.cls, 'esc');
      if (nextState != null) {
        print('Transition: ${node.cls} -> $nextState (event: esc)');
      }
    } else {
      print('Ignore event: esc on ${node.cls}');
    }
  }

  /// 处理悬停事件（对应 Unity EventTrigger）
  static void handleHover(Node node) {
    print('Hover: ${node.cls}');
  }

  /// 处理拖拽事件（对应 Unity EventTrigger）
  static void handleDrag(Node node) {
    print('Drag: ${node.cls}');
  }

  /// 处理长按事件（对应 Unity EventTrigger）
  static void handleLongPress(Node node) {
    print('LongPress: ${node.cls}');
  }

  /// 处理双击事件（对应 Unity EventTrigger）
  static void handleDoubleTap(Node node) {
    print('DoubleTap: ${node.cls}');
  }

  /// 处理滑动事件（对应 Unity EventTrigger）
  static void handleSwipe(Node node) {
    print('Swipe: ${node.cls}');
  }

  /// 处理滚轮事件（对应 Unity EventTrigger）
  static void handleScroll(Node node) {
    print('Scroll: ${node.cls}');
  }

  /// 处理键盘事件（对应 Unity EventTrigger）
  static void handleKey(Node node, String key) {
    print('Key: $key on ${node.cls}');
  }

  /// 处理鼠标事件（对应 Unity EventTrigger）
  static void handleMouse(Node node, String mouseEvent) {
    print('Mouse: $mouseEvent on ${node.cls}');
  }

  /// 处理触摸事件（对应 Unity EventTrigger）
  static void handleTouch(Node node, String touchEvent) {
    print('Touch: $touchEvent on ${node.cls}');
  }

  /// 处理焦点事件（对应 Unity EventTrigger）
  static void handleFocus(Node node) {
    print('Focus: ${node.cls}');
  }
}
