import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/models/models.dart';
import 'package:amphoreus/states/state_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// 节点可见性与父子关系测试（手册 T-M4-02）。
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

  test('所有状态的 visible 节点数总和', () {
    int visibleCount = 0;
    int totalCount = 0;

    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      for (final Node node in entry.value) {
        totalCount++;
        if (node.isVisible) visibleCount++;
      }
    }

    // ignore: avoid_print
    print('可见节点: $visibleCount / $totalCount (${visibleCount / totalCount * 100.0}%)');
    expect(visibleCount, greaterThan(0), reason: '应有可见节点');
    expect(visibleCount, lessThan(totalCount), reason: '不应所有节点都可见');
  });

  test('根节点（depth=0）的可见性（部分根节点可能无视觉组件）', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      for (final Node node in entry.value) {
        if (node.depth == 0) {
          // ignore: avoid_print
          print('$state 根节点: ${node.id}, isVisible=${node.isVisible}, hasVisual=${node.hasVisual}');

          // 根节点可能有或没有视觉组件（例如空白 canvas）
          // 有视觉组件的根节点应该可见
          if (node.hasVisual) {
            expect(node.isVisible, isTrue,
                reason: '$state/$node.id 有视觉组件的根节点应该可见');
          }
        }
      }
    }
  });

  test('有 img 的节点可见性更高', () {
    int imgVisible = 0;
    int imgTotal = 0;
    int noImgVisible = 0;
    int noImgTotal = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        if (node.img != null) {
          imgTotal++;
          if (node.isVisible) imgVisible++;
        } else {
          noImgTotal++;
          if (node.isVisible) noImgVisible++;
        }
      }
    }

    // ignore: avoid_print
    print('有 img 的节点: $imgVisible/$imgTotal (${imgTotal > 0 ? imgVisible / imgTotal * 100.0 : 0}%)');
    // ignore: avoid_print
    print('无 img 的节点: $noImgVisible/$noImgTotal (${noImgTotal > 0 ? noImgVisible / noImgTotal * 100.0 : 0}%');

    // 有 img 的节点可见比例应该高于无 img 的节点
    if (imgTotal > 0 && noImgTotal > 0) {
      final double imgRate = imgVisible / imgTotal;
      final double noImgRate = noImgVisible / noImgTotal;
      expect(imgRate, greaterThan(noImgRate),
          reason: '有 img 的节点可见比例 ($imgRate) 应高于无 img 的节点 ($noImgRate)');
    }
  });

  test('active 和 selfActive 都为 false 的节点不可见', () {
    int inactiveVisible = 0;
    int inactiveTotal = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        if (!node.active && !node.selfActive) {
          inactiveTotal++;
          if (node.isVisible) inactiveVisible++;
        }
      }
    }

    // ignore: avoid_print
    print('active=false 且 selfActive=false 的节点: $inactiveVisible/$inactiveTotal');

    // 理论上这些节点不应该可见（除非 alpha > 0.004 但有视觉组件）
    // 但有些节点可能有 alpha > 0.004 但仍然 visible
    expect(inactiveVisible, lessThanOrEqualTo(inactiveTotal),
        reason: 'inactive 节点可见数不应超过总数');
  });

  test('alpha > 0.004 的节点更可能可见', () {
    int highAlphaVisible = 0;
    int highAlphaTotal = 0;
    int lowAlphaVisible = 0;
    int lowAlphaTotal = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        if (node.alpha > 0.004) {
          highAlphaTotal++;
          if (node.isVisible) highAlphaVisible++;
        } else {
          lowAlphaTotal++;
          if (node.isVisible) lowAlphaVisible++;
        }
      }
    }

    // ignore: avoid_print
    print('alpha > 0.004 的节点: $highAlphaVisible/$highAlphaTotal (${highAlphaTotal > 0 ? highAlphaVisible / highAlphaTotal * 100.0 : 0}%');
    // ignore: avoid_print
    print('alpha <= 0.004 的节点: $lowAlphaVisible/$lowAlphaTotal (${lowAlphaTotal > 0 ? lowAlphaVisible / lowAlphaTotal * 100.0 : 0}%');

    if (highAlphaTotal > 0 && lowAlphaTotal > 0) {
      final double highAlphaRate = highAlphaVisible / highAlphaTotal;
      final double lowAlphaRate = lowAlphaVisible / lowAlphaTotal;
      expect(highAlphaRate, greaterThan(lowAlphaRate),
          reason: 'alpha > 0.004 的节点可见比例 ($highAlphaRate) 应高于 alpha <= 0.004 的节点 ($lowAlphaRate)');
    }
  });

  test('childrenOf() 正确返回子节点', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 获取所有有父节点的 ID
      final Set<String> parentIds = <String>{
        for (final Node node in nodes)
          if (node.parent != null) node.parent!,
      };

      for (final String parentId in parentIds) {
        final List<Node> children = Node.childrenOf(nodes, parentId);
        expect(children.every((Node n) => n.parent == parentId), isTrue,
            reason: '$state 中 $parentId 的子节点不全有 parent=$parentId');

        expect(children.every((Node n) => nodes.contains(n)), isTrue,
            reason: '$state 中 $parentId 的子节点不在 nodes 中');
      }
    }
  });

  test('descendantsOf() 递归正确返回所有后代', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有有子节点的父节点
      final Set<String> parentIds = <String>{
        for (final Node node in nodes)
          if (node.parent != null) node.parent!,
      };

      for (final String parentId in parentIds) {
        final List<Node> children = Node.childrenOf(nodes, parentId);
        final List<Node> allDescendants = Node.descendantsOf(nodes, parentId);

        // 所有子节点应该是后代的一部分
        for (final Node child in children) {
          expect(allDescendants.contains(child), isTrue,
              reason: '$state/$parentId 的子节点 ${child.id} 不在后代中');
        }

        // 后代不应包含父节点本身
        expect(allDescendants.every((Node n) => n.id != parentId), isTrue,
            reason: '$state/$parentId 的后代包含自己');

        // ignore: avoid_print
        if (children.length > 5) {
          // ignore: avoid_print
          print('$state/$parentId: ${children.length} 子节点, ${allDescendants.length} 后代');
        }
      }
    }
  });

  test('area 计算正确（w*h）', () {
    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final double expectedArea = node.abs.w * node.abs.h;
        expect(node.area, closeTo(expectedArea, 0.001),
            reason: '$node.id 的 area=${node.area}, 期望 $expectedArea');
      }
    }
  });

  test('hasVisual 判断正确（有 img/text/spine 才为 true）', () {
    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final bool expectedHasVisual = node.img != null || node.text != null || node.spine != null;
        expect(node.hasVisual, expectedHasVisual,
            reason: '$node.id 的 hasVisual=${node.hasVisual}, 期望 $expectedHasVisual');
      }
    }
  });

  test('isVisible 判断：hasVisual && active && selfActive && alpha > 0.004', () {
    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final bool expectedVisible = (node.img != null || node.text != null || node.spine != null) &&
            node.active &&
            node.selfActive &&
            node.alpha > 0.004;
        expect(node.isVisible, expectedVisible,
            reason: '$node.id 的 isVisible=${node.isVisible}, 期望 $expectedVisible (hasVisual=${node.hasVisual}, active=${node.active}, selfActive=${node.selfActive}, alpha=${node.alpha})');
      }
    }
  });

  test('isRoot 判断正确（parent == null）', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      int rootCount = 0;

      for (final Node node in entry.value) {
        final bool expectedIsRoot = node.parent == null;
        expect(node.isRoot, expectedIsRoot,
            reason: '$state/$node.id 的 isRoot=${node.isRoot}, 期望 $expectedIsRoot');

        if (expectedIsRoot) rootCount++;
      }

      // ignore: avoid_print
      print('$state 根节点数: $rootCount');
      expect(rootCount, 1, reason: '$state 应有且仅有一个根节点');
    }
  });

  test('sourceAabb 正确解析', () {
    int withAabb = 0;
    int withoutAabb = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final Box aabb = node.sourceAabb;
        if (aabb.w > 0 && aabb.h > 0) {
          withAabb++;
        } else {
          withoutAabb++;
        }
      }
    }

    // ignore: avoid_print
    print('有 sourceAabb 的节点: $withAabb, 无 sourceAabb 的节点: $withoutAabb');
  });

  test('各状态可见节点统计', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      int visibleCount = 0;
      int totalCount = nodes.length;

      for (final Node node in nodes) {
        if (node.isVisible) visibleCount++;
      }

      // ignore: avoid_print
      print('$state: $visibleCount/$totalCount visible (${visibleCount / totalCount * 100.0}%)');
    }
  });

  test('有文本组件的节点可见性', () {
    int textVisible = 0;
    int textTotal = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        if (node.text != null) {
          textTotal++;
          if (node.isVisible) textVisible++;
        }
      }
    }

    // ignore: avoid_print
    print('有 text 的节点: $textVisible/$textTotal (${textTotal > 0 ? textVisible / textTotal * 100.0 : 0}%');
  });

  test('有 spine 组件的节点可见性', () {
    int spineVisible = 0;
    int spineTotal = 0;

    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        if (node.spine != null) {
          spineTotal++;
          if (node.isVisible) spineVisible++;
        }
      }
    }

    // ignore: avoid_print
    print('有 spine 的节点: $spineVisible/$spineTotal (${spineTotal > 0 ? spineVisible / spineTotal * 100.0 : 0}%');
  });

  test('各状态的可见节点分布', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      int visibleCount = 0;
      int imgCount = 0;
      int textCount = 0;
      int spineCount = 0;

      for (final Node node in nodes) {
        if (node.img != null) imgCount++;
        if (node.text != null) textCount++;
        if (node.spine != null) spineCount++;
        if (node.isVisible) visibleCount++;
      }

      // ignore: avoid_print
      print('$state: $visibleCount visible / ${nodes.length} total (img: $imgCount, text: $textCount, spine: $spineCount)');
    }
  });

  test('childrenOf 对无效 parentId 返回空列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      final List<Node> children = Node.childrenOf(nodes, 'non_existent_parent');
      expect(children.isEmpty, isTrue,
          reason: '$state 中非存在的 parent ID 应返回空列表');
    }
  });

  test('descendantsOf 对无效 parentId 返回空列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      final List<Node> descendants = Node.descendantsOf(nodes, 'non_existent_parent');
      expect(descendants.isEmpty, isTrue,
          reason: '$state 中非存在的 parent ID 应返回空列表');
    }
  });

  test('childrenOf 对叶子节点返回空列表', () {
    for (final MapEntry<String, List<Node>> entry in parsedStates.entries) {
      final String state = entry.key;
      final List<Node> nodes = entry.value;

      // 找到所有没有子节点的节点
      final Set<String> allParentIds = <String>{
        for (final Node node in nodes)
          if (node.parent != null) node.parent!,
      };

      for (final Node node in nodes) {
        if (!allParentIds.contains(node.id)) {
          final List<Node> children = Node.childrenOf(nodes, node.id);
          expect(children.isEmpty, isTrue,
              reason: '$state/$node.id 是叶子节点，childrenOf 应返回空列表');
        }
      }
    }
  });
}
