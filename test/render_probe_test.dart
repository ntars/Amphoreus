import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:amphoreus/models/node.dart';
import 'package:amphoreus/render/painter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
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
Future<void> _loadOfficialFonts() async {
  // `flutter_test` 的默认字体是 Ahem（所有字符都画成空心方块）。官方 UI 的
  // `text.font == "RPG_CN"` 必须显式注册成字体族，否则整片中文渲染成 □□□——
  // 这不是字符集问题，而是测试环境没有这个 family。
  final FontLoader loader = FontLoader('RPG_CN');
  loader.addFont(rootBundle.load('fonts/RPG_CN.ttf'));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 全部状态都要有 probe 截图，否则 `render_official_ref.py --compare` 会静默
  // `skip compare`，一半页面从来没被像素比对过。
  const List<String> states = <String>[
    'catalog', 'bookletPage', 'bookletCover', 'star', 'mail',
    'entrance', 'reward', 'talk', 'wikiDialog', 'wikiError',
  ];
  final Directory outDir = Directory('build/render_probe');

  for (final String state in states) {
    testWidgets('$state 用官方贴图渲染出满屏美术', (WidgetTester tester) async {
      await tester.runAsync(() async {
        outDir.createSync(recursive: true);
        await _loadOfficialFonts();

        final Map<String, dynamic> json = jsonDecode(
            File('assets/data/states/$state.json').readAsStringSync()) as Map<String, dynamic>;
        final List<Node> nodes = <Node>[
          for (final dynamic e in (json['nodes'] as List<dynamic>))
            if (e is Map<String, dynamic>) Node.fromJson(e),
        ]..sort((Node a, Node b) => a.order.compareTo(b.order));
        // 与运行时一致：只按官方 DFS 遍历序，`layer`/`depth` 不参与绘制顺序
        // （见 `lib/stage/stage.dart` 里同一处排序的注释）。

        final Map<String, ui.Image> images = <String, ui.Image>{};
        final Set<String> files = <String>{
          for (final Node n in nodes)
            if (n.img != null && n.img!.file.isNotEmpty) n.img!.file,
        };
        for (final String file in files) {
          // `img.file` 是运行时资源路径（`sprites/xxx.png`），而物理目录
          // 也是 `sprites/`，所以先剥前缀再拼，避免 `sprites/sprites/xxx.png`。
          // 原来只写 `File('sprites/$file')`：`assets/data/states/` 重新生成后
          // 9 条渲染探针全挂在这里（`PathNotFoundException`）。
          final String rel =
              file.startsWith('sprites/') ? file.substring(8) : file;
          final File src = File('sprites/$rel');
          final ByteData data = await src.readAsBytes().then(ByteData.sublistView);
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

        // `entrance` 是入场动画的起始姿态：342 个节点里 144 个未激活、其余多数 alpha
        // 还在 0，静态第一帧本来就几乎全空（实测 4.8%）。它在这里的作用是给
        // `tool/render_official_ref.py` 提供一张实渲染做逐像素对照（一致性 98.97%），
        // 不适合套「满屏美术」的判据。
        final double minCoverage = state == 'entrance' ? 0.03 : 0.20;
        expect(coverage, greaterThan(minCoverage),
            reason: '$state 只有 ${(coverage * 100).toStringAsFixed(1)}% 面积有内容');
        expect(colors.length, greaterThanOrEqualTo(512),
            reason: '$state 只有 ${colors.length} 种颜色，像色块兜底而不是官方贴图');
        image.dispose();
      });
    });
  }
}
