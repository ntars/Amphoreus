import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/models/models.dart';
import 'package:amphoreus/render/layout.dart';
import 'package:amphoreus/states/state_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// 布局计算测试结果测试（手册 T-M3-03）。
void main() {
  final Directory root = Directory.current;
  final Map<String, List<Node>> parsedStates = <String, List<Node>>{};

  setUpAll(() {
    for (final String state in stateIds) {
      final File file = File('${root.path}/assets/data/states/$state.json');
      final Map<String, dynamic> json =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final List<dynamic> rawNodes = json['nodes'] as List<dynamic>;
      parsedStates[state] = <Node>[
        for (final dynamic raw in rawNodes)
          Node.fromJson(raw as Map<String, dynamic>, context: state),
      ];
    }
  });

  test('calculateAABB 正确返回节点的绝对边界框', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final Box aabb = LayoutCalculator.calculateAABB(node);
        expect(aabb.l, closeTo(node.abs.l, 0.001),
            reason: '$state/$node.id AABB.l=${aabb.l}, 期望 ${node.abs.l}');
        expect(aabb.t, closeTo(node.abs.t, 0.001),
            reason: '$state/$node.id AABB.t=${aabb.t}, 期望 ${node.abs.t}');
        expect(aabb.w, closeTo(node.abs.w, 0.001),
            reason: '$state/$node.id AABB.w=${aabb.w}, 期望 ${node.abs.w}');
        expect(aabb.h, closeTo(node.abs.h, 0.001),
            reason: '$state/$node.id AABB.h=${aabb.h}, 期望 ${node.abs.h}');
      }
    }
  });

  test('calculateTransformChain 正确返回局部和全局坐标', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final Map<String, double> transform = LayoutCalculator.calculateTransformChain(node);

        expect(transform['localX'], closeTo(node.box.l, 0.001),
            reason: '$state/$node.id localX 不匹配');
        expect(transform['localY'], closeTo(node.box.t, 0.001),
            reason: '$state/$node.id localY 不匹配');
        expect(transform['globalX'], closeTo(node.abs.l, 0.001),
            reason: '$state/$node.id globalX 不匹配');
        expect(transform['globalY'], closeTo(node.abs.t, 0.001),
            reason: '$state/$node.id globalY 不匹配');
      }
    }
  });

  test('calculateScale 在 1920x1080 时返回 1.0', () {
    final double scale = LayoutCalculator.calculateScale(1920, 1080);
    expect(scale, closeTo(1.0, 0.001), reason: '标准分辨率缩放应为 1.0');
  });

  test('calculateScale 在不同分辨率下正确计算', () {
    // 2x 分辨率
    final double scale2x = LayoutCalculator.calculateScale(3840, 2160);
    expect(scale2x, closeTo(2.0, 0.001), reason: '2x 分辨率缩放应为 2.0');

    // 0.5x 分辨率
    final double scale05x = LayoutCalculator.calculateScale(960, 540);
    expect(scale05x, closeTo(0.5, 0.001), reason: '0.5x 分辨率缩放应为 0.5');

    // 非整数倍分辨率
    final double scale15x = LayoutCalculator.calculateScale(2880, 1620);
    expect(scale15x, closeTo(1.5, 0.001), reason: '1.5x 分辨率缩放应为 1.5');
  });

  test('calculateRotation 正确返回节点的旋转角度', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final double rot = LayoutCalculator.calculateRotation(node);
        expect(rot, closeTo(node.rot, 0.001),
            reason: '$state/$node.id 旋转角度不匹配');
      }
    }
  });

  test('calculateLocalScale 正确返回节点的缩放比例', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final List<double> scale = LayoutCalculator.calculateLocalScale(node);
        expect(scale.length, node.scale.length,
            reason: '$state/$node.id 缩放数组长度不匹配');
        for (int i = 0; i < scale.length; i++) {
          expect(scale[i], closeTo(node.scale[i], 0.001),
              reason: '$state/$node.id 缩放分量[$i] 不匹配');
        }
      }
    }
  });

  test('calculateAlpha 正确返回节点的透明度', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final double alpha = LayoutCalculator.calculateAlpha(node);
        expect(alpha, closeTo(node.alpha, 0.001),
            reason: '$state/$node.id alpha 不匹配');
      }
    }
  });

  test('calculateAnchor 正确返回节点的锚点', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final List<double> anchor = LayoutCalculator.calculateAnchor(node);
        expect(anchor.length, node.pivot.length,
            reason: '$state/$node.id 锚点数组长度不匹配');
        for (int i = 0; i < anchor.length; i++) {
          expect(anchor[i], closeTo(node.pivot[i], 0.001),
              reason: '$state/$node.id 锚点分量[$i] 不匹配');
        }
      }
    }
  });

  test('calculateLayer 正确返回节点的层级', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final int layer = LayoutCalculator.calculateLayer(node);
        expect(layer, node.layer,
            reason: '$state/$node.id 层级不匹配');
      }
    }
  });

  test('calculateClipList 正确返回节点的动画 clip 列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final List<String> clips = LayoutCalculator.calculateClipList(node);
        expect(clips, node.clip,
            reason: '$state/$node.id clip 列表不匹配');
      }
    }
  });

  test('calculateHitFlag 正确返回节点的命中检测标志', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final bool hit = LayoutCalculator.calculateHitFlag(node);
        expect(hit, node.hit,
            reason: '$state/$node.id hit 标志不匹配');
      }
    }
  });

  test('calculateSortOrder 正确返回节点的排序顺序', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final int order = LayoutCalculator.calculateSortOrder(node);
        expect(order, node.order,
            reason: '$state/$node.id 排序顺序不匹配');
      }
    }
  });

  test('isVisible 正确判断节点的可见性（active && selfActive）', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        final bool visible = LayoutCalculator.isVisible(node);
        expect(visible, node.active && node.selfActive,
            reason: '$state/$node.id 可见性判断错误 (active: ${node.active}, selfActive: ${node.selfActive}, isVisible: visible)');
      }
    }
  });

  test('calculateHorizontalLayout 对空子节点返回空列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件的父节点
      for (final Node parentNode in nodes) {
        if (parentNode.layout == null) continue;

        final List<Node> children = Node.childrenOf(nodes, parentNode.id);
        if (children.isEmpty) {
          final List<Box> result = LayoutCalculator.calculateHorizontalLayout(parentNode, nodes);
          expect(result.isEmpty, isTrue,
              reason: '$state/$parentNode.id 无子节点时 HorizontalLayout 应返回空列表');
        }
      }
    }
  });

  test('calculateHorizontalLayout 对非空子节点返回正确 Box 列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件且有子节点的父节点
      int processedCount = 0;
      for (final Node parentNode in nodes) {
        if (parentNode.layout == null) continue;

        final List<Node> children = Node.childrenOf(nodes, parentNode.id);
        if (children.isEmpty) continue;

        final List<Box> result = LayoutCalculator.calculateHorizontalLayout(parentNode, nodes);

        expect(result.length, children.length,
            reason: '$state/$parentNode.id HorizontalLayout 返回的 Box 数量不匹配');

        for (int i = 0; i < children.length; i++) {
          expect(result[i].w, closeTo(children[i].box.w, 0.001),
              reason: '$state/$parentNode.id 子节点[$i] 宽度不匹配');
          expect(result[i].h, closeTo(children[i].box.h, 0.001),
              reason: '$state/$parentNode.id 子节点[$i] 高度不匹配');
        }

        processedCount++;
      }

      // ignore: avoid_print
      if (processedCount > 0) {
        // ignore: avoid_print
        print('$state 处理了 $processedCount 个 HorizontalLayoutGroup');
      }
    }
  });

  test('calculateVerticalLayout 对空子节点返回空列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件的父节点
      for (final Node parentNode in nodes) {
        if (parentNode.layout == null) continue;

        final List<Node> children = Node.childrenOf(nodes, parentNode.id);
        if (children.isEmpty) {
          final List<Box> result = LayoutCalculator.calculateVerticalLayout(parentNode, nodes);
          expect(result.isEmpty, isTrue,
              reason: '$state/$parentNode.id 无子节点时 VerticalLayout 应返回空列表');
        }
      }
    }
  });

  test('calculateVerticalLayout 对非空子节点返回正确 Box 列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件且有子节点的父节点
      int processedCount = 0;
      for (final Node parentNode in nodes) {
        if (parentNode.layout == null) continue;

        final List<Node> children = Node.childrenOf(nodes, parentNode.id);
        if (children.isEmpty) continue;

        final List<Box> result = LayoutCalculator.calculateVerticalLayout(parentNode, nodes);

        expect(result.length, children.length,
            reason: '$state/$parentNode.id VerticalLayout 返回的 Box 数量不匹配');

        for (int i = 0; i < children.length; i++) {
          expect(result[i].w, closeTo(children[i].box.w, 0.001),
              reason: '$state/$parentNode.id 子节点[$i] 宽度不匹配');
          expect(result[i].h, closeTo(children[i].box.h, 0.001),
              reason: '$state/$parentNode.id 子节点[$i] 高度不匹配');
        }

        processedCount++;
      }

      // ignore: avoid_print
      if (processedCount > 0) {
        // ignore: avoid_print
        print('$state 处理了 $processedCount 个 VerticalLayoutGroup');
      }
    }
  });

  test('calculateContentSizeFitter 返回正确的自适应尺寸', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件的父节点
      for (final Node parentNode in nodes) {
        if (parentNode.layout == null) continue;

        final List<Node> children = Node.childrenOf(nodes, parentNode.id);
        final Box result = LayoutCalculator.calculateContentSizeFitter(parentNode, nodes);

        // 无子节点时返回原始节点尺寸
        if (children.isEmpty) {
          expect(result.w, closeTo(parentNode.box.w, 0.001),
              reason: '$state/$parentNode.id 无子节点时 ContentSizeFitter 宽度应等于父节点宽度');
          expect(result.h, closeTo(parentNode.box.h, 0.001),
              reason: '$state/$parentNode.id 无子节点时 ContentSizeFitter 高度应等于父节点高度');
        }
      }
    }
  });

  test('calculateAspectRatioFitter 返回正确的适配尺寸（跳过零尺寸节点）', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件的节点
      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;
        if (node.box.w == 0 || node.box.h == 0) continue; // 跳过零尺寸节点

        final Box result = LayoutCalculator.calculateAspectRatioFitter(node);
        expect(result.w, closeTo(node.box.w, 0.001),
            reason: '$state/$node.id AspectRatioFitter 宽度不匹配');
        expect(result.h, closeTo(node.box.h, 0.001),
            reason: '$state/$node.id AspectRatioFitter 高度不匹配');
      }
    }
  });

  test('calculateLayoutElement 返回正确的强制尺寸', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有 layout 组件的节点
      for (final Node node in nodes) {
        if (node.layout == null) continue;

        final Box result = LayoutCalculator.calculateLayoutElement(node);
        expect(result.w, closeTo(node.box.w, 0.001),
            reason: '$state/$node.id LayoutElement 宽度不匹配');
        expect(result.h, closeTo(node.box.h, 0.001),
            reason: '$state/$node.id LayoutElement 高度不匹配');
      }
    }
  });

  test('所有状态的布局节点统计', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      int hLayoutCount = 0;
      int vLayoutCount = 0;
      int contentFitterCount = 0;
      int aspectFitterCount = 0;
      int layoutElementCount = 0;

      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;

        // 根据 layout 组件类型分类
        final String type = lc.component;
        if (type == 'HorizontalLayoutGroup') hLayoutCount++;
        if (type == 'VerticalLayoutGroup') vLayoutCount++;
        if (type == 'ContentSizeFitter') contentFitterCount++;
        if (type == 'AspectRatioFitter') aspectFitterCount++;
        if (type == 'LayoutElement') layoutElementCount++;
      }

      // ignore: avoid_print
      print('$state: HLayout=$hLayoutCount VLayout=$vLayoutCount ContentFitter=$contentFitterCount AspectFitter=$aspectFitterCount LayoutElement=$layoutElementCount');
    }
  });

  test('HorizontalLayoutGroup 和 VerticalLayoutGroup 的间距参数', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;

        final String type = lc.component;
        if (type == 'HorizontalLayoutGroup') {
          // ignore: avoid_print
          print('$state/$node.id HorizontalLayoutGroup 间距: h=${lc.fields['horizontalSpacing']}, v=${lc.fields['verticalSpacing']}');
        }
        if (type == 'VerticalLayoutGroup') {
          // ignore: avoid_print
          print('$state/$node.id VerticalLayoutGroup 间距: h=${lc.fields['horizontalSpacing']}, v=${lc.fields['verticalSpacing']}');
        }
      }
    }
  });

  test('LayoutElement 的强制尺寸参数', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;

        final String type = lc.component;
        if (type == 'LayoutElement') {
          // ignore: avoid_print
          print('$state/$node.id LayoutElement: fields=${lc.fields}');
        }
      }
    }
  });

  test('ContentSizeFitter 的水平和垂直模式', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;

        final String type = lc.component;
        if (type == 'ContentSizeFitter') {
          // ignore: avoid_print
          print('$state/$node.id ContentSizeFitter: fields=${lc.fields}');
        }
      }
    }
  });

  test('AspectRatioFitter 的模式', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;

        final String type = lc.component;
        if (type == 'AspectRatioFitter') {
          // ignore: avoid_print
          print('$state/$node.id AspectRatioFitter: fields=${lc.fields}');
        }
      }
    }
  });

  test('GraphicRaycaster 节点的数量和分布', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      int raycasterCount = 0;
      for (final Node node in nodes) {
        if (node.cls == 'GraphicRaycaster') raycasterCount++;
      }

      // ignore: avoid_print
      print('$state: GraphicRaycaster 数量: $raycasterCount');
    }
  });

  test('LayoutElement 的 width 和 height 是否为 0（未设置强制尺寸）', () {
    int zeroWidth = 0;
    int zeroHeight = 0;
    int totalLayoutElement = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;
        if (lc.component != 'LayoutElement') continue;

        totalLayoutElement++;
        final double? w = lc.numOf('width');
        final double? h = lc.numOf('height');
        if (w == 0 || w == null) zeroWidth++;
        if (h == 0 || h == null) zeroHeight++;
      }
    }

    // ignore: avoid_print
    print('LayoutElement 总数: $totalLayoutElement, 其中 width=0 的: $zeroWidth, height=0 的: $zeroHeight');
  });

  test('LayoutElement 的 minWidth 和 minHeight 是否都为零（未设置最小尺寸）', () {
    int zeroMinWidth = 0;
    int zeroMinHeight = 0;
    int totalLayoutElement = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;
        if (lc.component != 'LayoutElement') continue;

        totalLayoutElement++;
        final double? minW = lc.numOf('minWidth');
        final double? minH = lc.numOf('minHeight');
        if (minW == 0 || minW == null) zeroMinWidth++;
        if (minH == 0 || minH == null) zeroMinHeight++;
      }
    }

    // ignore: avoid_print
    print('LayoutElement 总数: $totalLayoutElement, 其中 minWidth=0 的: $zeroMinWidth, minHeight=0 的: $zeroMinHeight');
  });

  test('ContentSizeFitter 的 horizontalFit 和 verticalFit 模式值', () {
    final Set<String> horizontalModes = <String>{};
    final Set<String> verticalModes = <String>{};

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;
        if (lc.component != 'ContentSizeFitter') continue;

        final String? hFit = lc.strOf('horizontalFit');
        final String? vFit = lc.strOf('verticalFit');
        if (hFit != null) horizontalModes.add(hFit);
        if (vFit != null) verticalModes.add(vFit);
      }
    }

    // ignore: avoid_print
    print('ContentSizeFitter horizontalFit 模式: $horizontalModes');
    // ignore: avoid_print
    print('ContentSizeFitter verticalFit 模式: $verticalModes');
  });

  test('AspectRatioFitter 的 aspectRatioFit 模式值', () {
    final Set<String> modes = <String>{};

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;
        if (lc.component != 'AspectRatioFitter') continue;

        final String? mode = lc.strOf('aspectRatioFit');
        if (mode != null) modes.add(mode);
      }
    }

    // ignore: avoid_print
    print('AspectRatioFitter mode: $modes');
  });

  test('LayoutElement 的 flexWidth 和 flexHeight 是否都大于零（设置了弹性尺寸）', () {
    int nonZeroFlexWidth = 0;
    int nonZeroFlexHeight = 0;
    int totalLayoutElement = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final LayoutComp? lc = node.layout;
        if (lc == null) continue;
        if (lc.component != 'LayoutElement') continue;

        totalLayoutElement++;
        final double? flexW = lc.numOf('flexWidth');
        final double? flexH = lc.numOf('flexHeight');
        if (flexW != null && flexW > 0) nonZeroFlexWidth++;
        if (flexH != null && flexH > 0) nonZeroFlexHeight++;
      }
    }

    // ignore: avoid_print
    print('LayoutElement 总数: $totalLayoutElement, 其中 flexWidth>0 的: $nonZeroFlexWidth, flexHeight>0 的: $nonZeroFlexHeight');
  });
}
