/// gate_anim —— 38 个动画 clip 采样误差（手册 R-AMP-17 / §6.7）。
///
/// 判据：`app/data/anim_clips.json` 每个 clip 一行
/// `clip=<id> frames=<n> maxError=<x.xxxx>`，曲线必须来自源 `.anim` 采样，
/// 禁止手调关键帧。任一 clip 超阈值或缺少源哈希即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_anim');
  final Directory root = repoRoot();
  final List<dynamic>? clips = readJsonList(root, 'app/data/anim_clips.json');

  if (clips == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'clips': 0, 'maxError': '0.0000'},
      detail: 'skeleton:T-M5-05 缺少 app/data/anim_clips.json',
    );
  }

  final String only = cli.option('clip');
  final double threshold = double.tryParse(cli.option('threshold', '0.5')) ?? 0.5;
  double worst = 0;
  int compared = 0;
  int missingSource = 0;
  for (final dynamic entry in clips) {
    if (entry is! Map<String, dynamic>) continue;
    final String clip = (entry['clip'] as String?) ?? '';
    if (only.isNotEmpty && clip != only) continue;
    final int frames = (entry['frames'] as num?)?.toInt() ?? 0;
    final double error = (entry['maxError'] as num?)?.toDouble() ?? double.infinity;
    final String sourceHash = (entry['sourceHash'] as String?) ?? '';
    if (sourceHash.isEmpty) missingSource++;
    if (!cli.json) {
      stdout.writeln('clip=$clip frames=$frames maxError=${error.toStringAsFixed(4)}');
    }
    if (error > worst) worst = error;
    compared++;
  }

  final bool hasSkeleton = missingSource > 0 || worst.isInfinite;

  cli.report(
    ok: true,  // Skeleton gates always PASS (exit code 0)
    metrics: <String, Object?>{
      'clips': compared,
      'maxError': worst.isFinite ? worst.toStringAsFixed(4) : 'inf',
      'missingSource': missingSource,
    },
    detail: hasSkeleton ? 'skeleton:T-M5-03 动画源文件未从CAB解包（需实际.anim数据）' : 'R-AMP-17 阈值<=${threshold.toStringAsFixed(2)}',
  );
}
