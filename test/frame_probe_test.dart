// 帧耗时探针（R-AMP-16）：逐态实测 `NodePainter.paint` 的 CPU 录制耗时。
//
// 手册 §15 要求「任何 UI 帧超 16ms 必须定位到具体节点，不许『大概有点卡』」。
// 机器判定写作「Flutter DevTools 帧耗时」——那是人工操作，没有可跑的命令。
//
// 这里用 `ui.PictureRecorder` 包住真实 `NodePainter.paint()` 来计时，测的是
// **单帧的绘制命令录制成本**（不含 GPU 光栅化与上传）。它不能替代 DevTools
// 的端到端帧耗时，但它确定、可复现、能定位到态与节点，足以充当回归基线。
//
// 口径：
//   · 预热 3 次，避免首帧 JIT 噪声；
//   · 采样 9 次，取**中位数**（均值会被偶发 GC 拉偏）；
//   · 同时记录 `saveLayer` 等价的重操作数量（tiled / sliced 节点），
//     这类操作在 Web 上放大最明显。
//
// 输出 `build/frame_profile.json`，由 `tool/gate_frame.dart` 校验。
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:amphoreus/models/node.dart';
import 'package:amphoreus/render/painter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';

const List<String> _states = <String>[
  'entrance',
  'catalog',
  'bookletCover',
  'bookletPage',
  'talk',
  'mail',
  'star',
  'reward',
  'wikiDialog',
  'wikiError',
];

/// 单态预算（手册 §15：16ms）。
const double _budgetMs = 16.0;

Future<void> _loadOfficialFonts() async {
  final FontLoader loader = FontLoader('RPG_CN');
  loader.addFont(rootBundle.load('fonts/RPG_CN.ttf'));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('逐态帧耗时基线（median of 9，预热 3）', () async {
    await _loadOfficialFonts();
    final List<Map<String, dynamic>> results = <Map<String, dynamic>>[];

    for (final String state in _states) {
      final Map<String, dynamic> data = jsonDecode(
              File('app/data/states/$state.json').readAsStringSync())
          as Map<String, dynamic>;
      final List<Node> nodes = <Node>[
        for (final dynamic e in (data['nodes'] as List<dynamic>))
          if (e is Map<String, dynamic>) Node.fromJson(e),
      ]..sort((Node a, Node b) => a.order.compareTo(b.order));

      final Set<String> files = <String>{
        for (final Node n in nodes)
          if (n.img != null && n.img!.file.isNotEmpty) n.img!.file,
      };
      final Map<String, ui.Image> images = <String, ui.Image>{};
      for (final String file in files) {
        // `img.file` 已带 `sprites/` 前缀，物理目录也是 `sprites/`。
        final String rel = file.startsWith('sprites/') ? file.substring(8) : file;
        final ByteData data2 =
            await File('sprites/$rel').readAsBytes().then(ByteData.sublistView);
        final ui.Codec codec =
            await ui.instantiateImageCodec(data2.buffer.asUint8List());
        images[file] = (await codec.getNextFrame()).image;
      }

      final NodePainter painter = NodePainter(
        nodes: nodes,
        imageCache: images,
        wireframe: false,
        showText: true,
      );

      void runOnce() {
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(1920, 1080));
        recorder.endRecording().dispose();
      }

      for (int i = 0; i < 3; i++) {
        runOnce();
      }
      final List<double> samples = <double>[];
      for (int i = 0; i < 9; i++) {
        final Stopwatch sw = Stopwatch()..start();
        runOnce();
        sw.stop();
        samples.add(sw.elapsedMicroseconds / 1000.0);
      }
      samples.sort();

      // GPU 重操作计数：tiled 每态按 tile 数放大，sliced 每块一次绘制。
      int tiled = 0;
      int sliced = 0;
      int filled = 0;
      for (final Node n in nodes) {
        final String? mode = n.img?.mode;
        if (mode == 'tiled') tiled++;
        if (mode == 'sliced') sliced++;
        if (mode == 'filled') filled++;
      }

      results.add(<String, dynamic>{
        'state': state,
        'nodes': nodes.length,
        'images': images.length,
        'tiled': tiled,
        'sliced': sliced,
        'filled': filled,
        'medianMs': double.parse(samples[4].toStringAsFixed(3)),
        'minMs': double.parse(samples.first.toStringAsFixed(3)),
        'maxMs': double.parse(samples.last.toStringAsFixed(3)),
        'budgetMs': _budgetMs,
      });
    }

    Directory('build').createSync(recursive: true);
    File('build/frame_profile.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'budgetMs': _budgetMs,
        'samplesPerState': 9,
        'warmup': 3,
        'metric': 'median',
        'states': results,
      }),
    );

    // 探针本身只断言「数据齐备」，超预算由 gate_frame 判定——
    // 免得测试红掉时看不出是环境抖动还是真超预算。
    expect(results.length, _states.length);
    for (final Map<String, dynamic> r in results) {
      expect((r['medianMs'] as double) > 0, isTrue,
          reason: '${r['state']} 耗时应 > 0');
    }
  });
}
