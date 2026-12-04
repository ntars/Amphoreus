// layout —— M3 渲染层布局计算（T-M3-03）。

import 'dart:math' as math;
import '../models/node.dart';
import '../models/box.dart';

class LayoutCalculator {
  /// 计算节点的 AABB（绝对边界框）
  static Box calculateAABB(Node node) {
    return Box(node.abs.l, node.abs.t, node.abs.w, node.abs.h);
  }

  /// 计算节点的变换链（localPosition → globalPosition）
  static Map<String, double> calculateTransformChain(Node node) {
    return {
      'localX': node.box.l,
      'localY': node.box.t,
      'globalX': node.abs.l,
      'globalY': node.abs.t,
    };
  }

  /// 计算节点的缩放比例（对应 Unity CanvasScaler）
  static double calculateScale(double screenWidth, double screenHeight) {
    const double refW = 1920;
    const double refH = 1080;

    return math.sqrt(screenWidth / refW) * math.sqrt(screenHeight / refH);
  }

  /// 计算节点的旋转角度（对应 Unity localEulerAngles.z）
  static double calculateRotation(Node node) {
    return node.rot;
  }

  /// 计算节点的缩放比例（对应 Unity localScale）
  static List<double> calculateLocalScale(Node node) {
    return node.scale;
  }

  /// 计算节点的透明度（对应 Unity Canvas.alpha）
  static double calculateAlpha(Node node) {
    return node.alpha;
  }

  /// 计算节点的锚点（对应 Unity RectTransform.pivot）
  static List<double> calculateAnchor(Node node) {
    return node.pivot;
  }

  /// 计算节点的层级（对应 Unity RectTransform.rectTransform）
  static int calculateLayer(Node node) {
    return node.layer;
  }

  /// 计算节点的动画 clip 列表（对应 Unity AnimationClip）
  static List<String> calculateClipList(Node node) {
    return node.clip;
  }

  /// 计算节点的命中检测标志（对应 Unity RectTransform.hit）
  static bool calculateHitFlag(Node node) {
    return node.hit;
  }

  /// 计算节点的排序顺序（对应 Unity RectTransform.order）
  static int calculateSortOrder(Node node) {
    return node.order;
  }

  /// 判断节点是否可见（对应 Unity RectTransform.isVisible）
  static bool isVisible(Node node) {
    return node.active && node.selfActive;
  }

  // ── 实际布局计算 ──

  /// 计算 HorizontalLayoutGroup 的子节点位置。
  static List<Box> calculateHorizontalLayout(Node parentNode, List<Node> allNodes) {
    final List<Node> children = Node.childrenOf(allNodes, parentNode.id);
    if (children.isEmpty) return const <Box>[];

    final double paddingL = parentNode.box.l;
    final double startY = parentNode.box.t;

    // 获取间距（从 layout 组件）
    final double spacing = parentNode.layout?.horizontalSpacing ?? 0;

    final List<Box> result = <Box>[];
    double cursorX = paddingL;

    for (final Node child in children) {
      final double childW = child.box.w;
      final double childH = child.box.h;

      // 应用 LayoutElement 的强制尺寸
      final double? fw = child.layout?.forcedWidth;
      final double? fh = child.layout?.forcedHeight;

      final double w = fw ?? childW;
      final double h = fh ?? childH;

      // 计算子节点位置（锚点在左下角）
      final Box abs = Box(cursorX, startY + (childH - h) * 0.5, w, h);
      result.add(abs);

      cursorX += w + spacing;
    }

    return result;
  }

  /// 计算 VerticalLayoutGroup 的子节点位置。
  static List<Box> calculateVerticalLayout(Node parentNode, List<Node> allNodes) {
    final List<Node> children = Node.childrenOf(allNodes, parentNode.id);
    if (children.isEmpty) return const <Box>[];

    final double startX = parentNode.box.l;
    final double paddingT = parentNode.box.t;

    // 获取间距（从 layout 组件）
    final double spacing = parentNode.layout?.verticalSpacing ?? 0;

    final List<Box> result = <Box>[];
    double cursorY = paddingT;

    for (final Node child in children) {
      final double childW = child.box.w;
      final double childH = child.box.h;

      // 应用 LayoutElement 的强制尺寸
      final double? fw = child.layout?.forcedWidth;
      final double? fh = child.layout?.forcedHeight;

      final double w = fw ?? childW;
      final double h = fh ?? childH;

      // 计算子节点位置（锚点在左上角）
      final Box abs = Box(startX + (childW - w) * 0.5, cursorY, w, h);
      result.add(abs);

      cursorY += h + spacing;
    }

    return result;
  }

  /// 计算 ContentSizeFitter 的自适应尺寸。
  static Box calculateContentSizeFitter(Node parentNode, List<Node> allNodes) {
    final List<Node> children = Node.childrenOf(allNodes, parentNode.id);
    if (children.isEmpty) return Box(0, 0, parentNode.box.w, parentNode.box.h);

    // 找到所有子节点的最小/最大边界
    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = -double.infinity;
    double maxY = -double.infinity;

    for (final Node child in children) {
      final Box abs = calculateAABB(child);
      if (abs.w <= 0 || abs.h <= 0) continue;

      minX = math.min(minX, abs.l);
      minY = math.min(minY, abs.t);
      maxX = math.max(maxX, abs.right);
      maxY = math.max(maxY, abs.bottom);
    }

    if (minX == double.infinity) {
      return Box(0, 0, parentNode.box.w, parentNode.box.h);
    }

    return Box(minX, minY, maxX - minX, maxY - minY);
  }

  /// 计算 AspectRatioFitter 的尺寸（保持宽高比）。
  static Box calculateAspectRatioFitter(Node parentNode) {
    // 从 layout fields 中获取 aspectRatio（如果有）
    final double? aspectRatio = parentNode.layout?.numOf('aspectRatio');

    // 根据父节点尺寸计算适配后的尺寸
    final double parentW = parentNode.box.w;
    final double parentH = parentNode.box.h;

    final double ratio = aspectRatio ?? (parentW / parentH);

    double w, h;
    if (parentW / parentH > ratio) {
      // 父节点更宽：以高度为准
      h = parentH;
      w = h * ratio;
    } else {
      // 父节点更高：以宽度为准
      w = parentW;
      h = w / ratio;
    }

    // 居中放置
    final double offsetX = (parentW - w) * 0.5;
    final double offsetY = (parentH - h) * 0.5;

    return Box(parentNode.box.l + offsetX, parentNode.box.t + offsetY, w, h);
  }

  /// 计算 LayoutElement 的强制尺寸。
  static Box calculateLayoutElement(Node parentNode) {
    final double? fw = parentNode.layout?.forcedWidth;
    final double? fh = parentNode.layout?.forcedHeight;

    if (fw != null && fh != null) {
      // 强制宽高都指定：居中放置
      final double offsetX = (parentNode.box.w - fw) * 0.5;
      final double offsetY = (parentNode.box.h - fh) * 0.5;
      return Box(parentNode.box.l + offsetX, parentNode.box.t + offsetY, fw, fh);
    } else if (fw != null) {
      // 只强制宽度：高度自适应
      return Box(parentNode.box.l, parentNode.box.t, fw, parentNode.box.h);
    } else if (fh != null) {
      // 只强制高度：宽度自适应
      return Box(parentNode.box.l, parentNode.box.t, parentNode.box.w, fh);
    }

    // 无强制尺寸：返回原始节点
    return calculateAABB(parentNode);
  }

  /// 综合计算：根据组件类型选择布局策略。
  static List<Box> calculateAllLayouts(List<Node> nodes) {
    final Map<String, List<Box>> grouped = <String, List<Box>>{};

    for (final Node node in nodes) {
      final String? component = node.layout?.component;
      if (component == null) continue;

      switch (component) {
        case 'HorizontalLayoutGroup':
          grouped.putIfAbsent('horizontal', () => <Box>[]);
          grouped['horizontal']!.addAll(calculateHorizontalLayout(node, nodes));
        case 'VerticalLayoutGroup':
          grouped.putIfAbsent('vertical', () => <Box>[]);
          grouped['vertical']!.addAll(calculateVerticalLayout(node, nodes));
        case 'ContentSizeFitter':
          grouped.putIfAbsent('contentSize', () => <Box>[]);
          grouped['contentSize']!.add(calculateContentSizeFitter(node, nodes));
        case 'AspectRatioFitter':
          grouped.putIfAbsent('aspectRatio', () => <Box>[]);
          grouped['aspectRatio']!.add(calculateAspectRatioFitter(node));
        case 'LayoutElement':
          grouped.putIfAbsent('layoutElement', () => <Box>[]);
          grouped['layoutElement']!.add(calculateLayoutElement(node));
        default:
          // 未知组件：跳过（如 GraphicRaycaster）
          break;
      }
    }

    return grouped.values.expand((List<Box> boxes) => boxes).toList(growable: false);
  }

  /// 获取所有布局组件的类型统计。
  static Map<String, int> countLayoutComponents(List<Node> nodes) {
    final Map<String, int> counts = <String, int>{};

    for (final Node node in nodes) {
      final String? component = node.layout?.component;
      if (component != null) {
        counts.update(component, (int value) => value + 1, ifAbsent: () => 1);
      }
    }

    return counts;
  }
}
