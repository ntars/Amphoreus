/// gate_notice —— 三处声明一致（R-AMP-12/13 / 手册 §9.5）。
///
/// 旧实现只检查若干锚点字符串是否存在，且 `about.json` 根本不存在时
/// 仍报 `ok:true, facts:6`——第三处声明缺失却判通过，「六项事实一致」
/// 从未真正比对。
///
/// 现逐处（README / NOTICE / app/data/about.json）抽取六项事实，要求：
///   1. 三处都存在（about 缺失即 FAIL）；
///   2. 六项事实在三处各自都被覆盖；
///   3. 无相互矛盾（一处说属于 MIT、另一处说不属于 → FAIL）；
///   4. about 有指向 NOTICE 的链接。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:io';
import 'lib/gate_io.dart';

/// 六项事实：(键, 说明, 命中正则)。
const List<(String, String, String)> _facts = <(String, String, String)>[
  ('unofficial', '非官方/玩家二创', r'非官方'),
  ('study', '研究性复刻', r'研究性|研究、学习|学习'),
  ('noncommercial', '不用于商业用途', r'不用于.{0,6}商业|非商业'),
  ('no-affiliation', '与米哈游无隶属/赞助/背书', r'无隶属|无.{0,4}隶属|无赞助|无背书'),
  ('assets-mihoyo', '素材版权归米哈游', r'素材.{0,10}(归|属).{0,6}米哈游|版权归.{0,6}米哈游'),
  ('font-not-mit', 'RPG_CN.ttf 不属于 MIT', r'RPG_CN\.ttf[^。\n]{0,30}不属于 ?MIT|不属于 ?MIT[^。\n]{0,30}RPG_CN'),
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_notice');
  final Directory root = repoRoot();
  final File readme = File('${root.path}/README.md');
  final File notice = File('${root.path}/NOTICE');
  final Map<String, dynamic>? about = readJsonMap(root, 'app/data/about.json');

  if (!readme.existsSync() || !notice.existsSync()) {
    cli.environmentError('缺少 README.md 或 NOTICE');
  }
  if (about == null) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'sources': 2, 'facts': _facts.length, 'mismatches': 1},
      detail: 'R-AMP-13 三处声明缺一处：app/data/about.json 不存在',
    );
  }

  final String readmeText = readme.readAsStringSync();
  final String noticeText = notice.readAsStringSync();
  final String aboutText = (about['facts'] as List<dynamic>? ?? const <dynamic>[])
      .whereType<String>()
      .join('\n');
  final String aboutAll = '$aboutText\n${about['noticeLink'] ?? ''}';

  final Map<String, String> sources = <String, String>{
    'README': readmeText,
    'NOTICE': noticeText,
    'ABOUT': aboutAll,
  };

  final List<String> problems = <String>[];
  // 六项事实在每处的覆盖情况。
  final Map<String, List<String>> missingBySource = <String, List<String>>{};
  for (final MapEntry<String, String> src in sources.entries) {
    final List<String> miss = <String>[];
    for (final (String key, String label, String pattern) in _facts) {
      final bool hit = RegExp(pattern).hasMatch(src.value);
      if (!hit) miss.add('$key($label)');
    }
    if (miss.isNotEmpty) missingBySource[src.key] = miss;
    for (final String m in miss) {
      problems.add('${src.key} 缺事实 $m');
    }
  }

  // 矛盾检测：任一处出现「素材/字体属于 MIT」且前面没有「不」即与 not-mit 冲突。
  // 用逐句扫描，避免 `不属于 MIT` 被误判为肯定。
  final RegExp mitMention = RegExp(r'属于 ?MIT');
  for (final MapEntry<String, String> src in sources.entries) {
    for (final String sentence in src.value.split(RegExp(r'[。\n；;]'))) {
      if (mitMention.hasMatch(sentence) && !sentence.contains('不属于')) {
        problems.add('${src.key} 声称素材/字体属于 MIT（矛盾）');
        break;
      }
    }
  }

  // ── 许可清单三方一致性（R-AMP-12 / R-AMP-13 的漏洞补丁）──
  //
  // 上面六项 facts 只查「话术」——项目是什么、版权归谁、字体不属 MIT。
  // 但 `about.json` 还有一份**结构化**的 `licenses` 清单，写明哪个目录
  // 用哪个许可证。原来这门禁**一次都没读过它**：
  // 把 `原创文档 → MIT` 改成 `WTFPL`，`gate_notice` 照样 PASS。
  //
  // 于是「代码 Apache-2.0、文档 MIT、素材不属两者」这套边界只剩
  // 文字表述在守，结构化数据可以随便改而无人过问。
  final List<dynamic> licenses =
      (about['licenses'] as List<dynamic>?) ?? const <dynamic>[];
  int licenseRows = 0;
  for (final dynamic raw in licenses) {
    if (raw is! Map<String, dynamic>) continue;
    licenseRows++;
    final String layer = (raw['layer'] as String?) ?? '';
    final String lic = (raw['license'] as String?) ?? '';
    if (layer.isEmpty || lic.isEmpty) {
      problems.add('about.licenses 有一项缺 layer 或 license');
      continue;
    }
    // 素材层**不许**标成 MIT / Apache-2.0（R-AMP-12：素材版权归米哈游）。
    if (layer.contains('素材') &&
        (lic.contains('MIT') || lic.contains('Apache'))) {
      problems.add('about.licenses 把素材层标成了 $lic（应为「不属于」类）');
    }
    // 每一项的许可证都必须在 README 与 NOTICE 里有落点，否则三处不一致。
    //
    // 判据按层分开，别指望整句匹配：
    //   * 素材层的 `license` 是一整句话（「不属于上述任何许可，版权归米哈游」），
    //     README/NOTICE 里当然不会逐字出现。素材层要查的是**版权归属**
    //     ——「米哈游」必须出现，这才对应 R-AMP-12 的边界。
    //   * 其余层（代码 / 文档）`license` 是 SPDX 名，取关键词比对
    //     （`Apache-2.0` → `Apache`，避免措辞差异 `Apache License 2.0`）。
    //
    // 第一版对素材层也做整句比对，立刻报了两条假问题。
    final String key = layer.contains('素材')
        ? '米哈游'
        : (lic.contains('Apache')
            ? 'Apache'
            : (lic.contains('MIT') ? 'MIT' : lic));
    for (final MapEntry<String, String> src in <String, String>{
      'README': readmeText,
      'NOTICE': noticeText,
    }.entries) {
      if (!src.value.contains(key)) {
        problems.add('${src.key} 未提及 about.licenses 里的 $lic（层：$layer，'
            '缺关键词「$key」）');
      }
    }
  }
  if (licenseRows < 3) {
    problems.add('about.licenses 只有 $licenseRows 项，'
        '三类内容（代码/文档/素材）必须分别声明');
  }

  // 字体边界必须单列（R-AMP-12）：NOTICE 必须提到 RPG_CN.ttf。
  if (!noticeText.contains('RPG_CN.ttf')) {
    problems.add('NOTICE 未单列 RPG_CN.ttf');
  }
  // about 必须指向 THIRD-PARTY.md。
  final String aboutLink = (about['noticeLink'] as String?) ?? '';
  if (!aboutLink.contains('NOTICE')) {
    problems.add('关于页未指向 NOTICE');
  }

  cli.report(
    ok: problems.isEmpty,
    metrics: <String, Object?>{
      'sources': sources.length,
      'facts': _facts.length,
      'licenseRows': licenseRows,
      'mismatches': problems.length,
      'about': 'present',
      'missingBySource': missingBySource,
    },
    detail: problems.isEmpty
        ? 'R-AMP-13 三处声明六项事实逐条一致'
        : problems.take(6).join('; '),
  );
}
