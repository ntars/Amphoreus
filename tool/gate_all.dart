/// gate_all —— 按手册顺序串跑 16 个门禁（assets → sprites → bundle → notice →
/// seed → save → geometry → anim → anim_curves → nav → pixel → pwa → coverage →
/// font_glyphs → sim → materials）。
///
/// coverage 是 §0.4 第 13 条判据（覆盖率不低于声明值），补在第 11 个门禁之后。
/// font_glyphs 是判据 4「字形覆盖」的机器判定（§6.11 / T-M2-04），旧
/// font_verify.dart 只查文件存在，这里补上真正的 cmap 比对。各门禁用 `--json`
/// 跑，本脚本负责把它渲染成一行 `PASS <gate> k=v ...`，最后一行汇总。任一 gate 退出 1 → 本脚本退出 1；任一 gate 退出 2 → 退出 2。
///
///   dart run tool/gate_all.dart          # 默认 fail-fast：第一个 FAIL 立即停
///   dart run tool/gate_all.dart --all    # 全部跑完（要一份完整失败清单时用）
///   dart run tool/gate_all.dart --json   # JSON 输出
///
/// 默认 fail-fast 是手册 §14 第 1332 行的原文要求：「任何一步非 0 立刻停，
/// 不继续跑后面的。理由：`pixel` 要起浏览器、要 3 分钟，前面 7 步只要 20 秒。
/// 让快速失败先失败。」这是**无条件**的，不是可选项——原来写成 `--fail-fast`
/// 开关、默认却是全跑完，等于把手册的强制要求降级成了偏好。
///
/// 退出码：0 全部通过 / 1 有 FAIL / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// 门禁执行表：(脚本名, 额外参数)。同一脚本可带不同参数跑多次——
/// `gate_seed --frozen` 是 R-AMP-10 的静态扫描，此前**从未**被 gate_all 跑到。
const List<(String, List<String>)> _order = <(String, List<String>)>[
  // 台账放最前：门禁脚本本身被人改过时，后面十九项的「PASS」都不作数。
  ('gate_acceptance', <String>[]),
  ('gate_assets', <String>[]),
  ('gate_screenshots', <String>[]),
  ('gate_version', <String>[]),
  ('gate_canon', <String>[]),
  ('gate_handoff', <String>[]),
  ('gate_lint', <String>[]),
  ('gate_blocked', <String>[]),
  ('gate_evidence', <String>[]),
  ('gate_frame', <String>[]),
  ('gate_docs', <String>[]),
  ('gate_todo', <String>[]),
  ('gate_errors', <String>[]),
  ('gate_doc_paths', <String>[]),
  ('gate_doc_numbers', <String>[]),
  ('gate_doc_tables', <String>[]),
  ('gate_sprites', <String>[]),
  ('gate_bundle', <String>[]),
  ('gate_notice', <String>[]),
  ('gate_seed', <String>[]),
  ('gate_seed', <String>['--frozen']),
  ('gate_save', <String>[]),
  ('gate_geometry', <String>[]),
  ('gate_anim', <String>[]),
  ('gate_anim_curves', <String>[]),
  ('gate_nav', <String>[]),
  // 与官方数据合成参照的逐像素比对。`gate_pixel` 证明「没退步」，
  // 这一项证明「没画错」——`mail` 全屏白就是它抓出来的（25.35%）。
  ('gate_official_ref', <String>[]),
  ('gate_pixel', <String>[]),
  // S2 自回归也必须跑。手册 R-AMP-05 的原话是「S1/S2 差异率必须 = 0」，
  // 两条并列。而 `_order` 里只有默认的 s1（entrance）、下面的 s3，
  // **s2（catalog）从来没在常规流程里执行过**——手动 `--scene s2` 是
  // `diff=0 total=2073600`，能过，但没人跑。
  //
  // 这是「强制要求被藏在可选参数后面」的第三个实例（前两个是
  // `--fail-fast` 默认 false、`--scene s3` 未接入）。
  ('gate_pixel', <String>[
    '--scene',
    's2',
  ]),
  // S3 分支必须也跑一次。
  //
  // 上一条只跑默认的 `--scene s1`。R-AMP-05 的 S3 冒烟（十态可打开 /
  // 不碎图 / 布局不炸）是上一轮才补上的，但 `gate_all` 从不传 `--scene s3`，
  // 那套检查就只在手动调用时才会执行——判据写好了没人跑，等于没写。
  //
  // 这与 `gate_pixel` 自身「S3 恒真」是同一类病的两个阶段：先是分支空着，
  // 补好之后又没接进常规流程。
  ('gate_pixel', <String>[
    '--scene',
    's3',
    '--reason',
    '常规三场景分流校验：S3 不做像素判定，只验能打开、不碎图、布局不炸',
  ]),
  ('gate_pwa', <String>[]),
  ('gate_coverage', <String>[]),
  ('gate_font_glyphs', <String>[]),
  ('gate_sim', <String>[]),
  ('gate_materials', <String>[]),
  ('gate_canvas', <String>[]),
  ('gate_sprite_paths', <String>[]),
  ('gate_field_usage', <String>[]),
];

Future<void> main(List<String> args) async {
  final bool json = args.contains('--json');
  // 默认 fail-fast；`--all` 显式要求跑完。
  // `--fail-fast` 仍然接受（保持向后兼容，语义与默认相同）。
  final bool failFast = !args.contains('--all');
  final Directory root = repoRoot();
  final String dart = Platform.resolvedExecutable;

  int failed = 0;
  int envFailed = 0;
  final List<Map<String, Object?>> rows = <Map<String, Object?>>[];

  for (final (String gate, List<String> extra) in _order) {
    final ProcessResult result = await Process.run(
      dart,
      <String>['run', '${root.path}/tool/$gate.dart', '--json', ...extra],
      workingDirectory: root.path,
    );
    if (result.exitCode == 2) envFailed++;

    // Parse payload first so fail-fast can use it.
    Map<String, dynamic>? payload;
    final String stdoutText = (result.stdout as String).trim();
    for (final String line in stdoutText.split('\n')) {
      final String trimmed = line.trim();
      if (!trimmed.startsWith('{')) continue;
      try {
        payload = jsonDecode(trimmed) as Map<String, dynamic>;
      } on FormatException {
        continue;
      }
    }

    final bool ok = result.exitCode == 0 && (payload?['ok'] as bool? ?? false);
    // 这里必须累加：此前 failed 只被声明、从未自增，导致任一子门禁 FAIL 时
    // 汇总行仍打 ALL PASS 且退出 0——判据 8/11/13 全靠 gate_all 的退出码，
    // 这个漏洞会让所有门禁形同虚设。
    if (!ok) failed++;
    final Map<String, dynamic> metrics =
        (payload?['metrics'] as Map<String, dynamic>?) ?? const <String, dynamic>{};

    // --fail-fast：遇到第一个 FAIL 立即退出。
    if (failFast && !ok) {
      // 环境未就绪（退出码 2）不是断言失败：`gate_anim` 在源头未解包时就是这一态。
      // 以前这里一律打印 `FAIL` 且丢掉 `detail`，于是「缺素材」和「数据造假」
      // 在终端上长得一模一样，排障全靠猜。
      final bool isEnv = result.exitCode == 2;
      final String err = (result.stderr as String).trim();
      if (err.isNotEmpty) stderr.writeln('  stderr: $err');
      final String body = metrics.entries
          .map((MapEntry<String, dynamic> e) => '${e.key}=${e.value}')
          .join(' ');
      // 同名脚本带不同参数时打上参数，否则两行 gate_seed 无法区分。
      final String label = extra.isEmpty ? gate : '$gate ${extra.join(' ')}';
      final String? hitDetail = payload?['detail'] as String?;
      stdout.writeln(
        '${isEnv ? 'ENV' : 'FAIL'} $label'
        '${body.isEmpty ? '' : ' $body'}'
        '${hitDetail == null ? '' : ' detail=$hitDetail'}',
      );
      if (json) {
        stdout.writeln(jsonEncode(<String, Object?>{
          'gate': 'gate_all',
          'ok': false,
          'gates': _order.length,
          'failed': 1,
          'environmentFailures': envFailed,
          'results': rows,
          'failFast': true,
          'environment': isEnv,
        }));
      } else {
        stdout.writeln(isEnv
            ? 'ENV (fail-fast) gates=${_order.length} env=$envFailed'
            : 'FAILED (fail-fast) gates=${_order.length} failed=1');
      }
      exit(isEnv ? 2 : 1);
    }

    final String? detail = payload?['detail'] as String?;

    rows.add(<String, Object?>{
      'gate': gate,
      'ok': ok,
      'exitCode': result.exitCode,
      'metrics': metrics,
      if (detail != null) 'detail': detail,
    });
    if (!json) {
      final String body = metrics.entries
          .map((MapEntry<String, dynamic> e) => '${e.key}=${e.value}')
          .join(' ');
      stdout.writeln(
        '${ok ? 'PASS' : 'FAIL'} $gate'
        '${body.isEmpty ? '' : ' $body'}'
        '${detail == null ? '' : ' detail=$detail'}',
      );
      if (result.exitCode != 0 && result.exitCode != 1) {
        final String err = (result.stderr as String).trim();
        if (err.isNotEmpty) stderr.writeln('  stderr: $err');
      }
    }
  }

  if (json) {
    stdout.writeln(jsonEncode(<String, Object?>{
      'gate': 'gate_all',
      'ok': failed == 0 && envFailed == 0,
      'gates': _order.length,
      'failed': failed,
      'environmentFailures': envFailed,
      'results': rows,
    }));
  } else {
    // 全绿才算 `ALL PASS`；有环境缺口时打 `ENV`（此前会印 `ALL PASS … env=1`
    // 然后退出 2——文字说通过、退出码说没通过）。
    stdout.writeln(
      '${failed > 0 ? 'FAILED' : (envFailed > 0 ? 'ENV' : 'ALL PASS')} '
      'gates=${_order.length} failed=$failed'
      '${envFailed > 0 ? ' env=$envFailed' : ''}',
    );
  }

  if (envFailed > 0) exit(2);
  exit(failed == 0 ? 0 : 1);
}
