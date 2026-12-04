import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:amphoreus/models/node.dart';
import 'package:amphoreus/render/painter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// 渲染探针：用真实状态数据 + 真实官方贴图，走真实 `NodePainter` 画一张 1920×1080，
/// 然后量化结果。
///
/// 为什么不直接 pump `Stage`：Stage 的加载链里有 `ui.instantiateImageCodec`，
/// 在 flutter_test 的 fake-async 环境里不会完成（永远停在「加载中…」），
/// 测出来的是加载页而不是成品。这里绕开 widget 生命周期，只验「数据 + 贴图 → 像素」，
/// 与 PWA 里 painter 的行为一致。
///
/// 判据（防「门禁全绿、屏幕全黑 / 全是色块」）：
///   * 内容覆盖 ≥ 20%：塔罗书是满屏 UI，不可能只有几个色块；
///   * 唯一颜色 ≥ 512：真贴图有渐变与抗锯齿；纯色兜底只有几十种。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const List<String> states = <String>['catalog', 'bookletPage', 'star', 'mail'];
  final Directory outDir = Directory('build/render_probe');

  for (final String state in states) {
    testWidgets('$state 用官方贴图渲染出满屏美术', (WidgetTester tester) async {
      await tester.runAsync(() async {
        outDir.createSync(recursive: true);

        final Map<String, dynamic> json = jsonDecode(
            File('assets/data/states/$state.json').readAsStringSync()) as Map<String, dynamic>;
        final List<Node> nodes = <Node>[
          for (final dynamic e in (json['nodes'] as List<dynamic>))
            if (e is Map<String, dynamic>) Node.fromJson(e),
        ]..sort((Node a, Node b) {
            if (a.layer != b.layer) return a.layer.compareTo(b.layer);
            if (a.depth != b.depth) return a.depth.compareTo(b.depth);
            return a.order.compareTo(b.order);
          });

        final Map<String, ui.Image> images = <String, ui.Image>{};
        final Set<String> files = <String>{
          for (final Node n in nodes)
            if (n.img != null && n.img!.file.isNotEmpty) n.img!.file,
        };
        for (final String file in files) {
          final ByteData data = await File('sprites/$file').readAsBytes().then(ByteData.sublistView);
          final ui.Codec codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
          images[file] = (await codec.getNextFrame()).image;
        }

        // 用官方真实 painter 画（关掉 wireframe，开启文字）。
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        final Canvas canvas = Canvas(recorder);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 1920, 1080),
          Paint()..color = const Color(0xFF11111A),
        );
        NodePainter(
          nodes: nodes,
          imageCache: images,
          wireframe: false,
          showText: true,
        ).paint(canvas, const Size(1920, 1080));
        final ui.Image image = await recorder.endRecording().toImage(1920, 1080);

        final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${outDir.path}/$state.png').writeAsBytesSync(png!.buffer.asUint8List());

        final ByteData raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final Uint8List px = raw.buffer.asUint8List();

        final Set<int> colors = <int>{};
        int nonBg = 0;
        for (int i = 0; i + 3 < px.length; i += 4) {
          // rawRgba：R,G,B,A
          final int c = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
          colors.add(c);
          if (!(px[i] == 17 && px[i + 1] == 17 && px[i + 2] == 26)) nonBg++;
        }
        final int total = px.length ~/ 4;
        final double coverage = nonBg / total;

        debugPrint('[PROBE] $state nodes=${nodes.length} images=${images.length} '
            'coverage=${(coverage * 100).toStringAsFixed(1)}% colors=${colors.length} '
            'png=${outDir.path}/$state.png');

        expect(coverage, greaterThan(0.20),
            reason: '$state 只有 ${(coverage * 100).toStringAsFixed(1)}% 面积有内容');
        expect(colors.length, greaterThanOrEqualTo(512),
            reason: '$state 只有 ${colors.length} 种颜色，像色块兜底而不是官方贴图');
        image.dispose();
      });
    });
  }
}
