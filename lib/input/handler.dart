// handler —— M4 交互层事件处理（T-M4-02）。

import 'dart:convert';


import '../game/star_collector.dart';
import '../models/node.dart';
import '../fsm/transitions.dart';
import '../states/state_data.dart';
import '../dev/log.dart';

/// 事件处理结果：包含目标状态（可为 null，表示无转换）。
class EventHandlerResult {
  const EventHandlerResult({required this.nextState, required this.eventType});

  /// 目标状态 ID（null = 无有效转换）。
  final String? nextState;

  /// 触发的事件类型。
  final String eventType;

  @override
  String toString() => 'EventHandlerResult($eventType -> ${nextState ?? "none"})';
}

class EventHandler {
  /// 从节点的 CSS 类名提取所属状态 ID。
  ///
  /// 每个 state JSON 的所有节点 cls 首 token 都是 `n-<stateId>`
  /// （实测十态 100% 一致，如 `n-catalog n-uiframe`）。此前把**整串 cls**
  /// 直接当 from 传给 Transitions.next，永远匹配不到状态 ID，导致点击导航
  /// 从未真正生效，只靠数字键快速切换兜底。
  static String? stateOf(Node node) {
    final String cls = node.cls;
    for (final String token in cls.split(RegExp(r'\s+'))) {
      if (token.startsWith('n-') && token.length > 2) {
        return token.substring(2);
      }
    }
    return null;
  }

  /// 处理点击事件（对应 Unity EventTrigger）。
  /// 返回转换结果，调用方可据此执行状态切换。
  static EventHandlerResult handle(Node node, String eventType) {
    final String? from = stateOf(node);
    if (from == null) {
      appLog('[AMPHOREUS] Ignore event: $eventType on ${node.cls} (no state token)');
      return EventHandlerResult(nextState: null, eventType: eventType);
    }
    if (Transitions.canTransition(from, eventType)) {
      final String? nextState = Transitions.next(from, eventType);
      appLog('[AMPHOREUS] Transition: $from -> $nextState (event: $eventType)');
      return EventHandlerResult(nextState: nextState, eventType: eventType);
    }
    appLog('[AMPHOREUS] Ignore event: $eventType on $from');
    return EventHandlerResult(nextState: null, eventType: eventType);
  }

  /// 处理 ESC 事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleEsc(Node node) {
    final String? from = stateOf(node);
    if (from == null) {
      return const EventHandlerResult(nextState: null, eventType: 'esc');
    }
    if (Transitions.canTransition(from, 'esc')) {
      final String? nextState = Transitions.next(from, 'esc');
      appLog('[AMPHOREUS] Transition: $from -> $nextState (event: esc)');
      return EventHandlerResult(nextState: nextState, eventType: 'esc');
    }
    appLog('[AMPHOREUS] Ignore event: esc on $from');
    return const EventHandlerResult(nextState: null, eventType: 'esc');
  }

  /// 处理悬停事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleHover(Node node) {
    appLog('[AMPHOREUS] Hover: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'hover');
  }

  /// 处理拖拽事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleDrag(Node node) {
    appLog('[AMPHOREUS] Drag: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'drag');
  }

  /// 处理长按事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleLongPress(Node node) {
    appLog('[AMPHOREUS] LongPress: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'longPress');
  }

  /// 处理双击事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleDoubleTap(Node node) {
    appLog('[AMPHOREUS] DoubleTap: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'doubleTap');
  }

  /// 处理滑动事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleSwipe(Node node) {
    appLog('[AMPHOREUS] Swipe: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'swipe');
  }

  /// 处理滚轮事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleScroll(Node node) {
    appLog('[AMPHOREUS] Scroll: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'scroll');
  }

  /// 处理键盘事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleKey(Node node, String key) {
    appLog('[AMPHOREUS] Key: $key on ${node.cls}');
    return EventHandlerResult(nextState: null, eventType: 'key:$key');
  }

  /// 处理鼠标事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleMouse(Node node, String mouseEvent) {
    appLog('[AMPHOREUS] Mouse: $mouseEvent on ${node.cls}');
    return EventHandlerResult(nextState: null, eventType: 'mouse:$mouseEvent');
  }

  /// 处理触摸事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleTouch(Node node, String touchEvent) {
    appLog('[AMPHOREUS] Touch: $touchEvent on ${node.cls}');
    return EventHandlerResult(nextState: null, eventType: 'touch:$touchEvent');
  }

  /// 处理焦点事件（对应 Unity EventTrigger）。
  static EventHandlerResult handleFocus(Node node) {
    appLog('[AMPHOREUS] Focus: ${node.cls}');
    return const EventHandlerResult(nextState: null, eventType: 'focus');
  }

  /// 快速状态切换（数字键 0-9 → stateIds[0..9]）。
  static EventHandlerResult handleQuickSwitch(int index) {
    if (index < 0 || index >= stateIds.length) {
      appLog('[AMPHOREUS] Quick switch: invalid index $index (max ${stateIds.length - 1})');
      return EventHandlerResult(nextState: null, eventType: 'quickSwitch:$index');
    }
    final String target = stateIds[index];
    appLog('[AMPHOREUS] Quick switch: $index -> $target');
    return EventHandlerResult(nextState: target, eventType: 'quickSwitch:$index');
  }

  /// 返回上一状态（基于导航历史）。
  static EventHandlerResult handleBack(String currentState, List<String> history) {
    if (history.isEmpty) {
      appLog('[AMPHOREUS] Back: no history from $currentState');
      return EventHandlerResult(nextState: null, eventType: 'back');
    }
    final String previous = history.removeLast();
    appLog('[AMPHOREUS] Back: $currentState -> $previous');
    return EventHandlerResult(nextState: previous, eventType: 'back');
  }

  /// 保存当前星图收集进度。
  static String? serializeArchive(StarCollector collector) {
    try {
      return collector.serialize();
    } catch (e) {
      appLog('[AMPHOREUS] Archive serialize failed: $e');
      return null;
    }
  }

  /// 从存档字符串恢复星图收集进度。
  static StarCollector? deserializeArchive(String json) {
    try {
      // 存档格式：base64(UTF8(JSON<List<bool>>))，与 StarCollector.serialize() 一致
      final String decoded = utf8.decode(base64Decode(json));
      final List<bool> collectedFlags = List<bool>.from(jsonDecode(decoded) as List);

      // 返回一个具有正确收集状态的虚拟 StarCollector（用于验证存档）
      // 实际恢复由 StarCollector.deserialize() 在已有 Collector 上执行
      return StarCollector(
        stars: collectedFlags.map((bool collected) => StarData(
          id: 'archive_star',
          pathId: 0,
          position: [0, 0],
          collected: collected,
          spriteName: '',
        )).toList(),
      );
    } catch (e) {
      appLog('[AMPHOREUS] Archive deserialize failed: $e');
      return null;
    }
  }
}
