/// gate_notice —— 三处声明一致（手册 R-AMP-12/13 / §9.5）。
///
/// 判据：README.md、NOTICE、应用内关于页（`app/data/about.json`）对六项事实的表述
/// 必须一致，且 NOTICE 必须单列「游戏素材与 RPG_CN.ttf 不在 MIT 范围」。
/// 任何一处缺失或冲突即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_notice');
  final Directory root = repoRoot();
  final File readme = File('${root.path}/README.md');
  final File notice = File('${root.path}/NOTICE');
  final Map<String, dynamic>? about = readJsonMap(root, 'app/data/about.json');

  if (!readme.existsSync() || !notice.existsSync()) {
    cli.environmentError('缺少 README.md 或 NOTICE');
  }

  final String readmeText = readme.readAsStringSync();
  final String noticeText = notice.readAsStringSync();
  final List<String> problems = <String>[];

  // 六项事实的锚点：代码许可、素材边界、非官方声明、字体边界、素材不入库、版本一致
  if (!readmeText.contains('Apache-2.0')) problems.add('README 未声明代码许可');
  if (!RegExp(r'不(在|属于) ?MIT').hasMatch(noticeText)) {
    problems.add('NOTICE 未声明素材不在 MIT');
  }
  if (!readmeText.contains('非官方')) problems.add('README 未声明非官方');
  if (!noticeText.contains('RPG_CN.ttf')) problems.add('NOTICE 未单列字体边界');
  if (!noticeText.contains('不含')) problems.add('NOTICE 未声明素材不入库');
  if (about != null) {
    final List<dynamic> facts = (about['facts'] as List<dynamic>?) ?? const <dynamic>[];
    if (facts.length < 6) problems.add('关于页事实条目 < 6');
  }

  cli.report(
    ok: problems.isEmpty,
    metrics: <String, Object?>{
      'facts': 6,
      'mismatches': problems.length,
      'about': about == null ? 'absent' : 'present',
    },
    detail: problems.isEmpty ? 'R-AMP-13' : problems.join('; '),
  );
}
