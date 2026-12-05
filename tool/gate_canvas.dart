/// gate_canvas —— `CanvasScaler` 配置必须「数据有、代码读」。
///
/// ## 这条门禁针对的失败形态
///
/// 十态 JSON 从第一天就带 `canvas` 块
/// （`{refW: 1920, refH: 1080, match: 0.5, scalerMode: ScaleWithScreenSize}`），
/// 但 `lib/` 里**没有一行代码读它**——`Stage.refW/refH/match` 是三个硬编码常量。
///
/// 值恰好相同，所以 `gate_pixel` 一直是 diff=0，看不出任何问题。
/// 这是**静默一致**：数据与代码各自漂移时没人拦。材质那条线就是被同样的
/// 「数据有、代码不读」骗了几轮（34 个材质有等级、有参数，零消费者）。
///
/// 所以本门禁不查像素，只查这层耦合是否真的存在：
///
///   1. 十态 `canvas` 块存在且字段齐全；
///   2. 十态之间**完全一致**——因为 `Stage` 只持有一个 `_canvasCfg`，
///      若各态 refW 不同，这个设计就是错的，必须改成按态配置；
///   3. `lib/stage/stage.dart` 必须调用 `CanvasComp.fromJson` 且用
///      `scaleFor(...)` 算缩放；
///   4. `stage.dart` 里**不得**再出现 `Stage.refW` / `Stage.refH` /
///      `Stage.match` 参与缩放（常量回退即等于没接数据）。
///
/// 任何一条不满足 → 退出 1。允许用 `--json` 取结构化结果。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

const List<String> _states = <String>[
  'entrance',
  'catalog',
  'star',
  'mail',
  'reward',
  'talk',
  'wikiDialog',
  'wikiError',
  'bookletCover',
  'bookletPage',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_canvas');
  final Directory root = repoRoot();
  final List<String> failures = <String>[];
  final Map<String, String> sigs = <String, String>{};
  int missing = 0;

  for (final String state in _states) {
    final File f = File('${root.path}/app/data/states/$state.json');
    if (!f.existsSync()) {
      failures.add('$state.json 不存在');
      missing++;
      continue;
    }
    final Object? decoded = jsonDecode(f.readAsStringSync());
    if (decoded is! Map<String, Object?>) {
      failures.add('$state.json 顶层不是对象');
      missing++;
      continue;
    }
    final Object? canvas = decoded['canvas'];
    if (canvas is! Map<String, Object?>) {
      failures.add('$state.json 缺 canvas 块');
      missing++;
      continue;
    }
    for (final String key in <String>[
      'refW', 'refH', 'match', 'scalerMode', 'scaleFactor', 'renderMode',
    ]) {
      if (!canvas.containsKey(key)) {
        failures.add('$state.json canvas 缺 $key');
        missing++;
      }
    }
    sigs[state] = '${canvas['refW']}x${canvas['refH']}'
        '/m${canvas['match']}/${canvas['scalerMode']}';
  }

  // 2) 十态一致
  final Set<String> distinct = sigs.values.toSet();
  if (distinct.length > 1) {
    failures.add('十态 canvas 不一致（${distinct.length} 种），'
        '而 Stage 只持有一个 _canvasCfg：$distinct');
  }

  // 3) stage 真的读数据
  final File stage = File('${root.path}/lib/stage/stage.dart');
  if (!stage.existsSync()) {
    failures.add('lib/stage/stage.dart 不存在');
  } else {
    // 去掉注释再看引用：注释里提到旧常量是**记录**，不是回退。
    // 第一版没剥注释，`Stage.refW` 在 53 行的说明文字里出现就被判成
    // 「缩放回退到硬编码」——判据比意图严，会逼人删掉有价值的注释。
    final String src = stage
        .readAsLinesSync()
        .map((String l) {
          final int i = l.indexOf('//');
          return i < 0 ? l : l.substring(0, i);
        })
        .join('\n');
    if (!src.contains('CanvasComp.fromJson')) {
      failures.add('stage.dart 未调用 CanvasComp.fromJson —— canvas 数据无人读');
    }
    if (!src.contains('.scaleFor(')) {
      failures.add('stage.dart 未用 scaleFor(...) 算缩放');
    }
    // 4) 常量不得参与缩放
    for (final String constant in <String>[
      'Stage.refW',
      'Stage.refH',
      'Stage.match',
    ]) {
      if (src.contains(constant)) {
        failures.add('stage.dart 仍引用 $constant —— 缩放回退到硬编码常量，'
            'canvas 数据等于没接');
      }
    }
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'states': _states.length,
      'withCanvas': sigs.length,
      'distinct': distinct.length,
      'missing': missing,
      'signature': distinct.length == 1 ? distinct.first : null,
    },
    detail: ok
        ? '十态 canvas 一致（${distinct.first}）且 stage.dart 真实消费'
        : failures.take(4).join('; '),
  );
}
