import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:amphoreus/anim/player.dart';
import 'package:amphoreus/render/sdf_loader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('测量 Stage 加载链各段耗时', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final Stopwatch sw = Stopwatch()..start();

      final Map<String, ui.Image> atlases = await SdfAtlasLoader.loadAll();
      debugPrint('[TIME] sdf-atlases ${atlases.length} = ${sw.elapsedMilliseconds}ms');
      sw.reset();

      final clips = await AnimationPlayer.loadAllClips();
      debugPrint('[TIME] clips ${clips.length} = ${sw.elapsedMilliseconds}ms');
      sw.reset();

      final String raw = await rootBundle.loadString('fonts/sdf_char_mapping.json');
      debugPrint('[TIME] sdf-map ${raw.length}B = ${sw.elapsedMilliseconds}ms');
      sw.reset();

      final Map<String, dynamic> json =
          jsonDecode(File('assets/data/states/catalog.json').readAsStringSync()) as Map<String, dynamic>;
      final Set<String> files = <String>{};
      void walk(dynamic n) {
        if (n is Map<String, dynamic>) {
          final dynamic img = n['img'];
          if (img is Map<String, dynamic> && img['file'] is String) files.add(img['file'] as String);
          for (final dynamic v in n.values) {
            walk(v);
          }
        } else if (n is List) {
          for (final dynamic v in n) {
            walk(v);
          }
        }
      }
      walk(json);
      debugPrint('[TIME] parse-json files=${files.length} = ${sw.elapsedMilliseconds}ms');
      sw.reset();

      for (final String f in files) {
        // `img.file` 可能已带 `sprites/` 前缀，直接拼会变成
        // `sprites/sprites/xxx.png` 而加载失败（与运行时同样的坑）。
        final ByteData d =
            await rootBundle.load(f.startsWith('sprites/') ? f : 'sprites/$f');
        final ui.Codec c = await ui.instantiateImageCodec(d.buffer.asUint8List());
        await c.getNextFrame();
      }
      debugPrint('[TIME] decode ${files.length} sprites = ${sw.elapsedMilliseconds}ms');
      sw.reset();

      final ByteData font = await rootBundle.load('fonts/RPG_CN.ttf');
      debugPrint('[TIME] font ${font.lengthInBytes}B = ${sw.elapsedMilliseconds}ms');
    });
  });
}
