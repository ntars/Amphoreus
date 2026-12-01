import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/models/models.dart';
import 'package:amphoreus/states/state_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// 十态解析测试（手册 T-M1-03）。
///
/// 断言的是**产物**而不是源：读 `assets/data/states/*.json`，这样规范化步骤
/// 一旦丢字段或改几何，测试立刻红。
void main() {
  final Directory root = Directory.current;
  final Map<String, List<Node>> parsedStates = <String, List<Node>>{};

  group('十八态之外的十态结构', () {
    for (final String state in stateIds) {
      test('$state 节点数 = ${stateNodeCounts[state]}', () {
        final File file = File('${root.path}/assets/data/states/$state.json');
        expect(file.existsSync(), isTrue, reason: '缺少产物 ${file.path}');

        final Map<String, dynamic> json =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        expect(json['schema'], 1);
        expect(json['state'], state);

        final Map<String, dynamic> canvas = json['canvas'] as Map<String, dynamic>;
        expect(canvas['refW'], 1920);
        expect(canvas['refH'], 1080);
        expect(canvas['match'], 0.5);

        final List<dynamic> rawNodes = json['nodes'] as List<dynamic>;
        expect(rawNodes.length, stateNodeCounts[state]);

        final List<Node> nodes = <Node>[
          for (final dynamic raw in rawNodes)
            Node.fromJson(raw as Map<String, dynamic>, context: state),
        ];
        parsedStates[state] = nodes;

        // 每个节点 24 个必填键都在（Node.fromJson 已强制，这里再核一次键集）。
        for (final Node node in nodes) {
          final List<String> missing = Node.missingKeys(node.toJson());
          expect(missing, isEmpty, reason: '$state/$node.id 缺 ${missing.join(',')}');
        }

        // id 唯一。
        expect(nodes.map((Node n) => n.id).toSet().length, nodes.length);

        // 父引用存在且 depth 自洽。
        final Map<String, Node> byId = <String, Node>{for (final Node n in nodes) n.id: n};
        for (final Node node in nodes) {
          if (node.parent == null) {
            expect(node.depth, 0, reason: '$state/$node.id 根节点 depth 非 0');
            continue;
          }
          final Node? parent = byId[node.parent];
          expect(parent, isNotNull, reason: '$state/$node.id 父 $node.parent 缺失');
          expect(node.depth, parent!.depth + 1,
              reason: '$state/$node.id depth 与父不自洽');
        }
      });
    }
  });

  test('十态节点总数 = 2983', () {
    expect(stateIds.length, 10);
    final int total = stateNodeCounts.values.fold<int>(0, (int a, int b) => a + b);
    expect(total, 2983);
    expect(stateNodeTotal, 2983);
  });

  test('越界节点只统计不断言（Unity 确实把翻页页放在画布外）', () {
    int outside = 0;
    int total = 0;
    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        total++;
        if (node.abs.l < 0 || node.abs.t < 0 || node.abs.right > 1920 || node.abs.bottom > 1080) {
          outside++;
        }
      }
    }
    expect(total, 2983);
    // 记录实际值，不放宽成「无所谓」：M3 渲染门禁仍按 abs 逐节点比对。
    // ignore: avoid_print
    print('越界节点 outside=$outside total=$total');
    expect(outside, lessThan(total));
  });

  test('有 img 的节点，非占位者必有 file 与 size', () {
    int placeholders = 0;
    int real = 0;
    for (final List<Node> nodes in parsedStates.values) {
      for (final Node node in nodes) {
        final ImageComp? img = node.img;
        if (img == null) continue;
        if (img.isPlaceholder) {
          placeholders++;
          continue;
        }
        real++;
        expect(img.file, isNotEmpty, reason: '${node.path} 有图但无 file');
        expect(img.size.length, 2, reason: '${node.path} size 不是二元组');
      }
    }
    expect(real, greaterThan(0));
    expect(placeholders, greaterThan(0), reason: 'dump 里确实有未赋值的 Image 占位');
  });
}
