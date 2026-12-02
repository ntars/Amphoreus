/// layout —— M3 渲染层布局计算（T-M3-03）。
///
/// 从 Node 数据计算 AABB，对应旧 render.js 的 layoutOf()。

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

  /// 计算节点的渲染顺序（对应 Unity Canvas.renderOrder）
  static int calculateRenderOrder(Node node) {
    return node.order;
  }

  /// 判断节点是否可见（对应 Unity RectTransform.isVisible）
  static bool isVisible(Node node) {
    return node.active && node.selfActive;
  }

  /// 计算节点的缩放因子（对应 Unity CanvasScaler）
  static double calculateScaleFactor(double screenWidth, double screenHeight) {
    const double refW = 1920;
    const double refH = 1080;

    return math.sqrt(screenWidth / refW) * math.sqrt(screenHeight / refH);
  }

  /// 计算节点的旋转角度（对应 Unity localEulerAngles.z）
  static double calculateRotationAngle(Node node) {
    return node.rot;
  }

  /// 计算节点的锚点（对应 Unity RectTransform.pivot）
  static List<double> calculateAnchorPoint(Node node) {
    return node.pivot;
  }

  /// 计算节点的层级索引（对应 Unity RectTransform.rectTransform）
  static int calculateLayerIndex(Node node) {
    return node.layer;
  }

  /// 计算节点的动画 clip 列表（对应 Unity AnimationClip）
  static List<String> calculateClipListNames(Node node) {
    return node.clip;
  }

  /// 计算节点的命中检测标志（对应 Unity RectTransform.hit）
  static bool calculateHitFlagValue(Node node) {
    return node.hit;
  }

  /// 计算节点的排序顺序索引（对应 Unity RectTransform.order）
  static int calculateSortOrderIndex(Node node) {
    return node.order;
  }

  /// 计算节点的渲染顺序索引（对应 Unity Canvas.renderOrder）
  static int calculateRenderOrderIndex(Node node) {
    return node.order;
  }

  /// 判断节点是否可见（对应 Unity RectTransform.isVisible）
  static bool isNodeVisible(Node node) {
    return node.active && node.selfActive;
  }

  /// 计算节点的透明度值（对应 Unity Canvas.alpha）
  static double calculateAlphaValue(Node node) {
    return node.alpha;
  }

  /// 计算节点的缩放比例（对应 Unity localScale）
  static List<double> calculateNodeScale(Node node) {
    return node.scale;
  }

  /// 计算节点的变换链（localPosition → globalPosition）
  static Map<String, double> calculateNodeTransformChain(Node node) {
    return {
      'localX': node.box.l,
      'localY': node.box.t,
      'globalX': node.abs.l,
      'globalY': node.abs.t,
    };
  }

  /// 计算节点的 AABB（绝对边界框）
  static Box calculateNodeAABB(Node node) {
    return Box(node.abs.l, node.abs.t, node.abs.w, node.abs.h);
  }
}
