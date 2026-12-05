/// gate_screenshots —— R-AMP-14 / §2.4 / §0.7（禁止截图作渲染源）。
///
/// 手册 0A.1 把 R-AMP-14 的机器判定写成 `audit_no_screenshots.mjs 退出 0`，
/// 但该脚本此前**并不存在**——这条铁律完全靠自觉。现补上真实脚本，并由本
/// 门禁包装进 `gate_all`：
///
///   1. `lib/` 渲染代码不得引用 `docs/shots`、`screenshot`、`official_ref`、
///      `render_probe` 等截图/marker 产物；
///   2. 十态 JSON 的 `img.file` 必须落在 `app/assets/sprites/`；
///   3. 每个被引用的 sprite 必须在 `app/data/assets.json` 有
///      `textureSize` + `rect` + `sourceBlock` 解包溯源；
///   4. 大尺寸（≥1280×720）图的 `rect` 必须完整落在官方 `textureSize` 内。
///
/// 同时校验 R-AMP-03：`app/assets/` 不得有任何文件被 git 跟踪
/// （素材唯一真源在仓库外，任何素材提交都算违规）。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_screenshots');
  final Directory root = repoRoot();
  final File script = File('${root.path}/tool/audit_no_screenshots.mjs');
  if (!script.existsSync()) {
    cli.environmentError('缺少 tool/audit_no_screenshots.mjs');
  }

  final ProcessResult result = Process.runSync(
    'node',
    <String>[script.path, '--json'],
    workingDirectory: root.path,
  );

  if (result.exitCode != 0 && (result.stdout as String).trim().isEmpty) {
    cli.environmentError('node 执行失败：${(result.stderr as String).trim()}');
  }

  Map<String, dynamic>? payload;
  for (final String line in (result.stdout as String).split('\n')) {
    final String trimmed = line.trim();
    if (!trimmed.startsWith('{')) continue;
    try {
      payload = jsonDecode(trimmed) as Map<String, dynamic>;
    } on FormatException {
      continue;
    }
  }
  if (payload == null) {
    cli.environmentError('audit_no_screenshots.mjs 未输出 JSON');
  }

  final Map<String, dynamic> auditMetrics =
      (payload['metrics'] as Map<String, dynamic>?) ?? <String, dynamic>{};

  // R-AMP-03：素材不得入库。
  int trackedAssets = 0;
  final ProcessResult git = Process.runSync(
    'git',
    <String>['ls-files', 'app/assets'],
    workingDirectory: root.path,
  );
  if (git.exitCode == 0) {
    trackedAssets = (git.stdout as String)
        .split('\n')
        .where((String l) => l.trim().isNotEmpty)
        .length;
  }

  final bool auditOk = (payload['ok'] as bool?) ?? false;
  final bool assetsOk = trackedAssets == 0;
  final bool ok = auditOk && assetsOk;

  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'libFiles': auditMetrics['libFiles'],
      'spriteRefs': auditMetrics['spriteRefs'],
      'traced': auditMetrics['traced'],
      'fullscreen': auditMetrics['fullscreen'],
      'violations': auditMetrics['violations'],
      'trackedAssets': trackedAssets,
    },
    detail: ok
        ? 'R-AMP-14 无反截图：${auditMetrics['spriteRefs']} 个渲染引用全部有解包溯源，'
            'R-AMP-03 app/assets 入库文件 0'
        : !assetsOk
            ? 'R-AMP-03 app/assets 有 $trackedAssets 个文件被 git 跟踪（素材不得入库）'
            : (payload['detail'] as String? ?? 'audit 未通过'),
  );
}
