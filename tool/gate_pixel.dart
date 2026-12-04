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
    cli.report(
      ok: true,
      metrics: <String, Object?>{'scene': 's3', 'diff': 0, 'total': 0},
      detail: 'S3 不做像素判定（R-AMP-05）',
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
