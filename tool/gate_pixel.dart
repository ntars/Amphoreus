/// gate_pixel —— 像素差异（手册 R-AMP-05 / §0.7 三场景分流）。
///
/// 判据：S1 首屏 / S2 改前改后差异率必须 **= 0**，输出 `diff=<n>` 与 `total=<m>`;
/// S3 不做像素判定。浏览器版本必须与 `web/gate.lock.json` 记录的引脚一致，否则环境错误。
///
/// 与旧版的关键区别：不再相信 `test/baseline/pixel_result.json` 里手写的 `diff: 0`，
/// 而是**现场重渲染**十态之一并与基线 PNG 逐像素比对（由 `tool/pixel_baseline.py`
/// 用真实 Chrome 完成）。基线本身也是真实截图，带 sha256 与 chrome 版本。
///
/// 为了让 diff 稳定＝0，截图统一走 `?freeze=1`：官方 AnimationClip 是时间驱动的，
/// 不冻结的话同一构建每次截图会落在不同帧。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';
import 'lib/gate_io.dart';
import 'lib/sha256.dart';

/// 场景 → 参与判定的状态。S1 是首屏，S2 是主界面（改前改后对比的对象）。
const Map<String, List<String>> _sceneStates = <String, List<String>>{
  's1': <String>['entrance'],
  's2': <String>['catalog'],
};

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_pixel');
  final Directory root = repoRoot();
  final String scene = cli.option('scene', 's1').toLowerCase();
  final bool live = cli.option('live', 'true') != 'false';
  final Map<String, dynamic>? lock = readJsonMap(root, 'web/gate.lock.json');
  final Map<String, dynamic>? manifest = readJsonMap(root, 'test/baseline/pixel_result.json');

  if (lock == null || manifest == null) {
    cli.environmentError(
        '缺少 web/gate.lock.json 或 test/baseline/pixel_result.json（先跑 tool/pixel_baseline.py）');
  }

  if (scene == 's3') {
    // S3 是「不做像素判定」，不是「什么都不做」。
    //
    // 旧实现直接 `ok: true, diff: 0, total: 0` 就返回了——**恒真**。手册
    // §0.7 的 S3 行写得很清楚：「不做像素判定，只验『能打开、不碎图、布局不炸』」。
    // 三件事一件没验。
    //
    // 这个空档有实际后果：手册禁区 6（第 589 行）点名的手法正是「模型解释
    // 『这点差异看不出来』」，处置是「必须定位到具体坐标或**改判为 S3 并写理由**」。
    // 而 `--scene s3` 既不要求理由，也不验证任何东西——想逃掉像素门禁，
    // 把参数从 s1 改成 s3 就行。
    //
    // 现在：
    //   1. 必须带 `--reason`（≥8 字符），把「为什么这是跨设备场景」写下来；
    //   2. 跑十态渲染探针，验「能打开」（十态齐全）/「不碎图」（无加载异常）/
    //      「布局不炸」（每态 nodes>0、images>0）。
    final String reason = cli.option('reason');
    if (reason.trim().length < 8) {
      cli.environmentError(
          'S3 必须用 `--reason` 写清为什么这次判定属于跨设备（≥8 字符）。'
          '手册禁区 6：把非 0 差异改判为 S3 是逃避像素门禁的手法之一，'
          '改判必须留下理由。');
    }
    final ProcessResult smoke = Process.runSync(
      'flutter',
      <String>['test', 'test/render_probe_test.dart'],
      workingDirectory: root.path,
    );
    final String smokeOut = '${smoke.stdout}\n${smoke.stderr}';
    final RegExp row = RegExp(
        r'\[PROBE\] (\w+) nodes=(\d+) images=(\d+) coverage=([\d.]+)%');
    final Map<String, List<int>> perState = <String, List<int>>{};
    for (final RegExpMatch m in row.allMatches(smokeOut)) {
      perState[m.group(1)!] = <int>[
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      ];
    }
    final List<String> problems = <String>[];
    if (smoke.exitCode != 0) {
      problems.add('渲染探针退出 ${smoke.exitCode}');
    }
    if (perState.length < 10) {
      problems.add('只渲染出 ${perState.length}/10 个状态——「能打开」不成立');
    }
    perState.forEach((String state, List<int> v) {
      if (v[0] <= 0) problems.add('$state nodes=0（布局炸了）');
      if (v[1] <= 0) problems.add('$state images=0（没有一张图）');
    });
    for (final String bad in <String>[
      'PathNotFoundException',
      'Unable to load asset',
      'EXCEPTION CAUGHT',
    ]) {
      if (smokeOut.contains(bad)) problems.add('探针出现 $bad（碎图/缺图）');
    }

    // 探针验不到「运行时那份图」。
    //
    // `test/render_probe_test.dart` 用 `File('sprites/$rel')` 相对仓库根读图，
    // 而运行时用的是 `app/assets/sprites/`。两份各 253 个文件、内容相同，
    // 所以平时看不出来。实测把 `app/assets/sprites/ui-whitebg-8299e898.png`
    // 移走（catalog 有 204 处引用它），探针照样 `images=478` PASS——
    // 它读的是根目录那一份，运行时那份缺了它不知道。
    //
    // S3 的「不碎图」必须验运行时目录：十态 json 里每个 `img.file` 都要在
    // `app/assets/sprites/` 下真实存在。
    int missingRuntime = 0;
    final String? firstMissing = () {
      final Directory statesDir = Directory('${root.path}/app/data/states');
      if (!statesDir.existsSync()) return 'app/data/states 不存在';
      final Set<String> refs = <String>{};
      void collect(Object? node) {
        if (node is Map<String, Object?>) {
          final Object? img = node['img'];
          if (img is Map<String, Object?>) {
            final Object? file = img['file'];
            if (file is String && file.isNotEmpty) refs.add(file);
          }
          for (final Object? v in node.values) {
            collect(v);
          }
        } else if (node is List<Object?>) {
          for (final Object? v in node) {
            collect(v);
          }
        }
      }

      for (final FileSystemEntity e in statesDir.listSync()) {
        if (e is! File || !e.path.endsWith('.json')) continue;
        final Object? doc = jsonDecode(e.readAsStringSync());
        if (doc == null) continue;
        collect(doc);
      }
      for (final String ref in refs) {
        final String rel = ref.startsWith('sprites/') ? ref.substring(8) : ref;
        if (!File('${root.path}/app/assets/sprites/$rel').existsSync()) {
          missingRuntime++;
          if (missingRuntime == 1) return rel;
        }
      }
      return null;
    }();
    if (missingRuntime > 0) {
      problems.add('运行时目录 app/assets/sprites/ 缺 $missingRuntime 张被引用的图'
          '（首个：$firstMissing）——探针读的是仓库根 sprites/，验不到这里');
    }
    final int totalNodes =
        perState.values.fold(0, (int a, List<int> b) => a + b[0]);
    final int totalImages =
        perState.values.fold(0, (int a, List<int> b) => a + b[1]);
    cli.report(
      ok: problems.isEmpty,
      metrics: <String, Object?>{
        'scene': 's3',
        'states': perState.length,
        'nodes': totalNodes,
        'images': totalImages,
        'pixelJudged': 'no',
      },
      detail: problems.isEmpty
          ? 'S3 不做像素判定（R-AMP-05）；冒烟通过：${perState.length} 态可打开、'
              '$totalImages 张图无加载异常、$totalNodes 个节点布局正常。理由：$reason'
          : problems.take(4).join('; '),
    );
  }

  final List<String>? states = _sceneStates[scene];
  if (states == null) {
    cli.environmentError('未知场景 `$scene`（支持 s1 / s2 / s3）');
  }

  final int total = (manifest['total'] as num?)?.toInt() ?? 0;
  final int tolerance = (manifest['tolerance'] as num?)?.toInt() ?? 0;
  final String pinned = (lock['chromeVersion'] as String?) ?? '';
  final String baselineBrowser = (manifest['chromeVersion'] as String?) ?? '';
  final Map<String, dynamic> entries =
      (manifest['states'] as Map<String, dynamic>?) ?? <String, dynamic>{};

  // 基线文件必须都在，且尺寸对得上。
  final List<String> missing = <String>[];
  for (final String state in states) {
    final File png = File('${root.path}/test/baseline/pixel/$state.png');
    if (!png.existsSync()) missing.add('$state.png');
    if (!entries.containsKey(state)) missing.add('$state:entry');
  }
  if (missing.isNotEmpty) {
    cli.environmentError('像素基线缺失：${missing.join(', ')}');
  }

  // 清单里记的 sha256 必须与 PNG 实际内容一致。
  //
  // 这个字段原来**无人读取**：改 `pixel_result.json` 里 `states.catalog.sha256`
  // 为 64 个 0，`gate_pixel --scene s2` 照样 `diff=0` PASS——`--check` 走的是
  // 逐像素比对，根本不看 json 的摘要。于是清单自称「带 sha256 的基线」
  // （`pixel_baseline.py` 的 docstring 原话），却没人验过那个值。
  //
  // 逐像素比对能发现「图变了」，摘要能在**不重渲染**的静态模式下发现同样的事，
  // 也让自报字段不再被无条件相信。
  final List<String> badDigest = <String>[];
  for (final String state in states) {
    final File png = File('${root.path}/test/baseline/pixel/$state.png');
    if (!png.existsSync()) continue; // 已在 missing 里报过
    final Map<String, dynamic>? entry =
        entries[state] as Map<String, dynamic>?;
    final String recorded = (entry?['sha256'] as String?) ?? '';
    if (recorded.isEmpty) {
      badDigest.add('$state 无语义摘要记录');
      continue;
    }
    final String actual = sha256Hex(png.readAsBytesSync());
    if (actual != recorded) {
      badDigest.add('$state 记录=${recorded.substring(0, 8)}… '
          '实际=${actual.substring(0, 8)}…');
    }
  }
  if (badDigest.isNotEmpty) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{
        'scene': scene,
        'states': states.join(','),
        'digestMismatch': badDigest.length,
      },
      detail: '基线 PNG 与清单 sha256 不符：${badDigest.take(3).join('; ')}',
    );
  }

  final bool pinOk = pinned.isNotEmpty && pinned == baselineBrowser;
  if (!pinOk) {
    cli.environmentError(
        '浏览器版本引脚不一致：gate.lock=$pinned baseline=$baselineBrowser（重跑 tool/pixel_baseline.py 或更新 lock）');
  }

  if (!live) {
    // 静态模式：只校验基线自身是否干净（不重渲染，供没有 Chrome 的环境使用）。
    final int recorded = (manifest['diff'] as num?)?.toInt() ?? -1;
    cli.report(
      ok: recorded == 0 && total == 1920 * 1080,
      metrics: <String, Object?>{
        'scene': scene,
        'diff': recorded,
        'total': total,
        'browserPin': 'match',
        'mode': 'static',
      },
      detail: 'R-AMP-05（静态：仅校验基线清单）',
    );
  }

  // 现场重渲染并逐像素比对。
  final ProcessResult run = Process.runSync(
    'python3',
    <String>[
      '${root.path}/tool/pixel_baseline.py',
      '--check',
      '--json',
      '--states',
      states.join(','),
    ],
    workingDirectory: root.path,
  );
  if (run.exitCode == 127) {
    cli.environmentError('缺少 python3，无法现场重渲染');
  }
  final String out = '${run.stdout}';
  final Map<String, dynamic>? report = _lastJsonObject(out);
  if (report == null) {
    final String err = '${run.stderr}'.trim();
    cli.environmentError('像素比对没产出 JSON（exit=${run.exitCode}）'
        '${err.isEmpty ? '' : '：${err.split('\n').first}'}');
  }

  final int diff = (report['diff'] as num?)?.toInt() ?? -1;
  final int compared = (report['total'] as num?)?.toInt() ?? 0;
  final String actualBrowser = (report['chromeVersion'] as String?) ?? '';
  final List<dynamic> drifted = (report['drifted'] as List<dynamic>?) ?? <dynamic>[];

  cli.report(
    ok: diff == 0 && compared == total && actualBrowser == pinned,
    metrics: <String, Object?>{
      'scene': scene,
      'states': states.join('+'),
      'diff': diff,
      'total': compared,
      'tolerance': tolerance,
      'browserPin': actualBrowser == pinned ? 'match' : 'mismatch',
      'mode': 'live',
      if (drifted.isNotEmpty) 'drifted': drifted.length,
    },
    detail: diff == 0
        ? 'R-AMP-05 现场重渲染与基线逐像素一致（freeze=1，tolerance=$tolerance）'
        : 'R-AMP-05 像素漂移：${drifted.take(3).map((dynamic e) => jsonEncode(e)).join(' ')}',
  );
}

/// 取多行输出里最后一个完整 JSON 对象（脚本会先打人读摘要，再打 JSON）。
Map<String, dynamic>? _lastJsonObject(String text) {
  for (final String line in text.split('\n').reversed) {
    final String trimmed = line.trim();
    if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) continue;
    try {
      final Object? decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      continue;
    }
  }
  return null;
}
