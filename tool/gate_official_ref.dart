/// gate_official_ref —— 与官方数据合成的参照图逐像素比对（手册 R-AMP-05 / §0.7）。
///
/// 判据：十态里**每一态**的 `match%` 都不得低于 `tool/official_ref_baseline.json`
/// 记录的下限。低于即 FAIL。
///
/// 与 `gate_pixel` 的分工，这是两种完全不同的问题：
///
///   · `gate_pixel` 查「我们自己前后一致」——diff=0，属 §0.7 的 S1/S2 自回归。
///     它能防退步，但对「一直稳定地画错」无感：错的东西每次都一样，diff 恒为 0。
///   · 本门禁查「与官方数据合成的参照一致」——`render_official_ref.py` 用
///     `assets/data/states/*.json`（官方 UI 树）+ `sprites/`（逐像素复核过的贴图）
///     **独立**画一张 1920×1080，再与 Flutter 实渲染逐像素比对。
///
/// 所以两者都绿才算数：一个证明没退步，一个证明没画错。
///
/// 为什么是「不低于基线」而不是「必须 ≥ 95%」：`mail` 只有 25.35%，根因是
/// `ScreenFrame/Gra` 的 mask 材质名在提取时丢失（`material: ""`），剩下纯白可画，
/// 把整屏盖成 (255,255,255)。这是 `docs/BLOCKED.md` 里已登记的材质阻塞，
/// 不是本轮能修的东西。基线化 = 承认现状 + 锁死不许再退。
///
/// 退出码：0 通过 / 1 低于基线 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// `  DIFF mail diff=1524417 total=2042180 worst=238 match=25.35% meanAbs=132.09`
final RegExp _diffLine = RegExp(
  r'DIFF (\w+) diff=(\d+) total=(\d+) worst=(\d+) match=([\d.]+)% meanAbs=([\d.]+)',
);

/// 浮点抖动容忍：0.05 个百分点。
const double _tolerance = 0.05;

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_official_ref');
  final Directory root = repoRoot();
  final String python = Platform.environment['PYTHON'] ?? 'python3';

  final ProcessResult run = Process.runSync(
    python,
    <String>['${root.path}/tool/render_official_ref.py', '--compare'],
    workingDirectory: root.path,
  );
  // 注意：`--compare` 在有差异时本身退出 1（差异是常态，`mail` 就是红的），
  // 所以不能拿 exitCode 当判据，只能解析输出。只有「一行 DIFF 都没有」才说明
  // 脚本没跑起来。
  final String out = '${run.stdout}\n${run.stderr}';

  final Map<String, double> live = <String, double>{};
  final Map<String, int> liveDiff = <String, int>{};
  final Map<String, int> liveMeanAbs = <String, int>{};
  for (final RegExpMatch m in _diffLine.allMatches(out)) {
    final String state = m.group(1)!;
    live[state] = double.parse(m.group(5)!);
    liveDiff[state] = int.parse(m.group(2)!);
    liveMeanAbs[state] = double.parse(m.group(6)!).round();
  }

  if (live.isEmpty) {
    final String tail = out
        .split('\n')
        .where((String l) => l.trim().isNotEmpty)
        .take(3)
        .join(' | ');
    cli.environmentError('render_official_ref.py 未产出任何 DIFF 行'
        '（退出 ${run.exitCode}）：$tail');
  }

  final File baselineFile =
      File('${root.path}/tool/official_ref_baseline.json');
  if (!baselineFile.existsSync()) {
    baselineFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
            'schema': 1,
            'tolerance': _tolerance,
            'note': '每态 match% 的下限。低于此值即 FAIL。mail 偏低是材质名在提取时'
                '丢失所致（docs/BLOCKED.md），基线化后只允许改进，不许退步。',
            'states': live,
          })}\n',
    );
    cli.report(
      ok: true,
      metrics: <String, Object?>{
        'states': live.length,
        'baseline': 'created',
      },
      detail: '无基线，已按当前值写入 tool/official_ref_baseline.json'
          '（${live.length} 态；这是承认现状，不是达标）',
    );
  }

  Map<String, dynamic> base;
  try {
    base = jsonDecode(baselineFile.readAsStringSync()) as Map<String, dynamic>;
  } catch (e) {
    cli.environmentError('official_ref_baseline.json 无法解析：$e');
  }
  final Map<String, dynamic> floor =
      (base['states'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  if (floor.isEmpty) {
    cli.environmentError('official_ref_baseline.json 的 states 为空');
  }

  final List<String> problems = <String>[];
  for (final MapEntry<String, dynamic> e in floor.entries) {
    final double? recorded = (e.value as num?)?.toDouble();
    final double? actual = live[e.key];
    if (recorded == null) {
      problems.add('${e.key} 基线值非法');
      continue;
    }
    if (actual == null) {
      problems.add('${e.key} 未出现在本次比对输出里（脚本漏渲或崩溃）');
      continue;
    }
    if (actual + _tolerance < recorded) {
      problems.add('${e.key} match=${actual.toStringAsFixed(2)}% '
          '< 基线 ${recorded.toStringAsFixed(2)}%'
          '（diff=${liveDiff[e.key]} meanAbs=${liveMeanAbs[e.key]}）');
    }
  }
  // 反向：本次多出来的状态也要报，避免「新状态不在基线里」被静默放过。
  for (final String state in live.keys) {
    if (!floor.containsKey(state)) {
      problems.add('$state 不在基线里（新增状态必须先写基线）');
    }
  }

  final double worst = live.entries
      .reduce((MapEntry<String, double> a, MapEntry<String, double> b) =>
          a.value <= b.value ? a : b)
      .value;
  final String weakest = live.entries
      .firstWhere((MapEntry<String, double> e) => e.value == worst)
      .key;

  cli.report(
    ok: problems.isEmpty,
    metrics: <String, Object?>{
      'states': live.length,
      'baseline': floor.length,
      'weakest': '$weakest=${worst.toStringAsFixed(2)}%',
      'below': problems.length,
      'tolerance': _tolerance,
    },
    detail: problems.isEmpty
        ? '${live.length} 态与官方数据合成参照的 match% 均不低于基线'
            '（最弱 $weakest=${worst.toStringAsFixed(2)}%）'
        : problems.take(4).join('; '),
  );
}
