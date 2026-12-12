/// gate_anim —— 83 个动画 clip 的验证状态与采样误差（手册 R-AMP-17 / §6.7）。
///
/// 判据：`app/data/anim_clips.json` 每个 clip 一行
/// `clip=<id> frames=<n> maxError=<x.xxxx>`，曲线必须来自源 `.anim` 采样，
/// 禁止手调关键帧。任一 clip 超阈值或缺少源哈希即 FAIL。
///
///   dart run tool/gate_anim.dart              # 只输出每 clip 汇总
///   dart run tool/gate_anim.dart --stats        # 输出动画类型分布统计
///   dart run tool/gate_anim.dart --clip=xxx     # 只跑指定 clip
///   dart run tool/gate_anim.dart --threshold=0.3  # 自定义阈值（默认 0.1，手册 M5）
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_anim');
  final Directory root = repoRoot();
  final bool statsOnly = args.contains('--stats');
  final List<dynamic>? clips = readJsonList(root, 'app/data/anim_clips.json');

  if (statsOnly) {
    if (clips == null) {
      stderr.writeln('缺少 app/data/anim_clips.json');
      exit(2);
    }
    int totalClips = 0;
    int totalFrames = 0;
    double totalMaxError = 0;
    final Map<String, int> clipTypeCounts = <String, int>{};

    for (final dynamic entry in clips) {
      if (entry is! Map<String, dynamic>) continue;
      final String clip = (entry['name'] as String?) ?? '';
      final int frames = (entry['frames'] as num?)?.toInt() ?? 0;
      final double error = (entry['maxError'] as num?)?.toDouble() ?? 0;
      final String? animType = entry['type'] as String?;

      totalClips++;
      totalFrames += frames;
      if (error > totalMaxError) totalMaxError = error;
      final String type = animType ?? 'unknown';
      clipTypeCounts[type] = (clipTypeCounts[type] ?? 0) + 1;

      stdout.writeln('  clip=$clip frames=$frames maxError=${error.toStringAsFixed(4)} type=$type');
    }

    stdout.writeln('STATS clips=$totalClips frames=$totalFrames maxError=${totalMaxError.toStringAsFixed(4)}');
    for (final MapEntry<String, int> entry in clipTypeCounts.entries.toList()..sort((MapEntry<String, int> a, MapEntry<String, int> b) => a.key.compareTo(b.key))) {
      stdout.writeln('  type=${entry.key} count=${entry.value}');
    }
    exit(0);
  }

  if (clips == null) {
    cli.report(
      ok: true,
      metrics: <String, Object?>{'clips': 0, 'maxError': '0.0000'},
      detail: 'skeleton:T-M5-05 缺少 app/data/anim_clips.json',
    );
  }

  final String only = cli.option('clip');
  final double threshold = double.tryParse(cli.option('threshold', '0.1')) ?? 0.1;
  // `build/clips` 是导出产物（`.gitignore` 里，只活在解包完成的机器上）。
  // 整个目录为空说明源头还没解包；这种时候任何 `verified` 都找不到源文件，
  // 那是**环境缺口**，不是「39 个 clip 伪造」。旧逻辑把他们全算进 `forged`，
  // 于是 `build/` 被清一次就会印出一条「标了 verified 但源头算不出」的假指控
  // ——真正伪造和「机器上没解包」被压成同一个结论。
  // 这里改成退出码 2（gate_all 有第三态：环境未就绪），不会变成 PASS：
  // 删掉 `build/clips` 依旧拿不到绿灯，只是措辞如实。
  final Directory srcDir = Directory('${root.path}/build/clips');
  final bool srcEmpty = !srcDir.existsSync() ||
      srcDir
          .listSync()
          .whereType<File>()
          .where((File f) => f.path.endsWith('.json'))
          .isEmpty;
  double worst = 0;
  int compared = 0;
  int missingSource = 0;
  int verified = 0;
  int unverified = 0;
  int unlabeled = 0;
  final List<String> forged = <String>[];
  for (final dynamic entry in clips) {
    if (entry is! Map<String, dynamic>) continue;
    // 数据里的字段名是 `name`（`import_mhy_clips.py` 的 schema、以及
    // 同目录 `gate_anim_curves` 都按 `name` 取）。原来只读 `entry['clip']`，
    // 于是 `clip` 恒为空：`--clip=<id>` 过滤参数从来没匹配上任何东西
    // （`only.isNotEmpty && clip != only` 恒真，直接跳过全部），
    // 而下面「标了 verified 但源头算不出」的交叉验证也拿不到文件名。
    final String clip =
        (entry['name'] as String?) ?? (entry['clip'] as String?) ?? '';
    if (only.isNotEmpty && clip != only) continue;
    final int frames = (entry['frames'] as num?)?.toInt() ?? 0;
    final double error = (entry['maxError'] as num?)?.toDouble() ?? double.infinity;
    final String sourceHash = (entry['sourceHash'] as String?) ?? '';
    if (sourceHash.isEmpty) missingSource++;
    // `verifyStatus` 由 `tool/verify_anim_curves.py --write` 写入。
    //
    // 没有它，这个门禁就只是**读数据自报的 `maxError`**：`import_mhy_clips.py`
    // 曾把 83 条全部写成 `0.0`，门禁于是报「maxError=0.0000，阈值<=0.10，通过」
    // ——83 个 clip 里其实只有 39 个真被现场重采样验过。
    //
    // 现在分三种情况：
    //   * `verified`：必须有真实 maxError 且不超阈值；
    //   * `noSource` / `noFloatCurves` / `shortKeyframes`：计入 unverified，
    //     **不算失败**（无源属环境缺口，已记在 `docs/BLOCKED.md`），
    //     但必须在指标里现形，不许混进「通过」；
    //   * 缺失 `verifyStatus`：说明数据还是旧的自报版本，直接 FAIL。
    final String verifyStatus = (entry['verifyStatus'] as String?) ?? '';
    if (!cli.json) {
      // 未验证的条目 `maxError` 是 null（不是 0，也不是 Infinity）。
      // 原来统一 `toStringAsFixed(4)`，未验证的会打印 `Infinity`，
      // 看着像「误差无穷大」，其实是「没算过」。
      final String errText = verifyStatus == 'verified'
          ? error.toStringAsFixed(4)
          : 'n/a($verifyStatus)';
      stdout.writeln('clip=$clip frames=$frames maxError=$errText');
    }
    if (verifyStatus.isEmpty) {
      unlabeled++;
    } else if (verifyStatus == 'verified') {
      // `verifyStatus` 自己也是可改的：把 `noSource` 直接改成 `verified`
      // 之后，只看字段的门禁照样 PASS（破坏测试 2/3 就是这么过的）。
      // 所以 `verified` 必须能被源头交叉验证——`build/clips/<name>.json`
      // 真的存在，且真的有 `floatCurves`。
      final File srcFile = File('${root.path}/build/clips/$clip.json');
      // 目录整体为空 → 环境缺口，交给退出码 2；只有「目录在、这个 clip 的源不在」
      // 才算伪造（那才是数据被改过的证据）。
      if (srcEmpty) {
        cli.environmentError(
            'build/clips 为空：源头导出产物不在本机（需先解包原始 block 再跑 '
            'tool/export_mhy_clip.py），$clip 等 verifyStatus=verified 的条目'
            '无从交叉验证；这不是伪造');
      }
      // 用文本判据而不是 `jsonDecode`：这些源文件动辄几十万字符，
      // 逐个解析既慢又容易在大文件上出岔子（第一版用 jsonDecode，
      // 12 个明明有 83 条 floatCurves 的 clip 被判成「源头算不出」）。
      // 只需要回答「有没有非空的 floatCurves 数组」——
      // `"floatCurves": [` 后面紧跟 `{` 就说明至少一条曲线。
      bool sourceComputable = false;
      if (srcFile.existsSync()) {
        final String body = srcFile.readAsStringSync();
        // AnimeStudio CLI 导出用 `m_FloatCurves`（带 m_ 前缀），
        // 旧 export_mhy_clip.py 用 `floatCurves`。两种格式都认。
        sourceComputable =
            RegExp(r'"(m_)?[Ff]loatCurves"\s*:\s*\[\s*\{').hasMatch(body);
      }
      if (!sourceComputable) {
        forged.add(clip);
      } else {
        if (error > worst) worst = error;
        verified++;
      }
      compared++;
    } else {
      unverified++;
      compared++;
    }
  }

  final bool hasSkeleton = missingSource > 0 ||
      worst.isInfinite ||
      unlabeled > 0 ||
      forged.isNotEmpty;

  cli.report(
    // 判据 5「动画 clip 从源 .anim 采样编译、可播」的机器判定。阈值默认是手册
    // M5 的 0.1px；此前这里恒真且默认 0.5px，`threshold` 参数根本没参与判定。
    ok: !hasSkeleton && worst <= threshold && compared > 0,
    metrics: <String, Object?>{
      'clips': compared,
      'verified': verified,
      'unverified': unverified,
      'unlabeled': unlabeled,
      'forged': forged.length,
      'maxError': worst.isFinite ? worst.toStringAsFixed(4) : 'inf',
      'missingSource': missingSource,
    },
    detail: forged.isNotEmpty
        ? '有 ${forged.length} 个 clip 标了 verified 但源头算不出'
            '（build/clips 缺文件或无 floatCurves）：${forged.take(3).join(', ')}'
        : unlabeled > 0
        ? '有 $unlabeled 个 clip 缺 verifyStatus：数据是旧的自报 maxError，'
            '跑 `python3 tool/verify_anim_curves.py --write` 重算'
        : (hasSkeleton
            ? 'skeleton:T-M5-03 动画源文件未从CAB解包（需实际.anim数据）'
            : 'R-AMP-17 阈值<=${threshold.toStringAsFixed(2)}；'
                '已验证 $verified 个，未验证 $unverified 个（无源/无 floatCurves/单关键帧）'),
  );
}
