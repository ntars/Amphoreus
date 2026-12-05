/// gate_frame —— R-AMP-16（任何 UI 帧超 16ms 必须定位到具体节点）。
///
/// 手册的机器判定写作「Flutter DevTools 帧耗时」——那是人工操作，没有可跑的
/// 命令，于是这条规则一直是「我知道要测，但没人测」。
///
/// 现在跑真实探针 `test/frame_probe_test.dart`（包住真实 `NodePainter.paint()`
/// 计时，预热 3 次、采样 9 次取中位数），读 `build/frame_profile.json` 校验：
///
///   1. 十态全部有耗时数字（缺一个态就说明探针被绕过）；
///   2. 中位耗时 ≤ `budgetMs`（16ms）；
///   3. **超预算的态必须在 `docs/FRAME.md` 里按 §15.4 四要素归因**：
///      超时节点 / 根因 / 处置 / 重跑门禁——缺一项 FAIL。
///      这一条是防「大概有点卡」的关键：数字红了但说不出是哪个节点，等于没定位。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

const List<String> _states = <String>[
  'entrance',
  'catalog',
  'bookletCover',
  'bookletPage',
  'talk',
  'mail',
  'star',
  'reward',
  'wikiDialog',
  'wikiError',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_frame');
  final Directory root = repoRoot();

  // 现场跑探针（不吃旧数据：旧 profile 会让「改完变慢」被掩盖）。
  final ProcessResult run = Process.runSync(
    'flutter',
    <String>['test', 'test/frame_probe_test.dart'],
    workingDirectory: root.path,
  );
  if (run.exitCode != 0) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'probe': 'failed'},
      detail: 'frame_probe_test 退出 ${run.exitCode}：'
          '${'${run.stdout}${run.stderr}'.split('\n').where((String l) => l.trim().isNotEmpty).take(2).join(' | ')}',
    );
  }

  final File profile = File('${root.path}/build/frame_profile.json');
  if (!profile.existsSync()) {
    cli.environmentError('探针未产出 build/frame_profile.json');
  }
  final Map<String, dynamic> data =
      jsonDecode(profile.readAsStringSync()) as Map<String, dynamic>;
  final double budget = (data['budgetMs'] as num).toDouble();
  final List<dynamic> states = data['states'] as List<dynamic>;

  final List<String> failures = <String>[];
  final Map<String, double> medians = <String, double>{};
  String worstState = '';
  double worstMs = 0;

  for (final dynamic raw in states) {
    final Map<String, dynamic> s = raw as Map<String, dynamic>;
    final String state = s['state'] as String;
    final double ms = (s['medianMs'] as num).toDouble();
    medians[state] = ms;
    if (ms > worstMs) {
      worstMs = ms;
      worstState = state;
    }
  }
  for (final String state in _states) {
    if (!medians.containsKey(state)) failures.add('缺状态 $state 的耗时');
  }

  // 超预算必须归因。
  final File frameDoc = File('${root.path}/docs/FRAME.md');
  final String doc = frameDoc.existsSync() ? frameDoc.readAsStringSync() : '';
  final List<String> over = medians.entries
      .where((MapEntry<String, double> e) => e.value > budget)
      .map((MapEntry<String, double> e) => e.key)
      .toList();

  if (over.isNotEmpty && !frameDoc.existsSync()) {
    failures.add('${over.length} 态超预算但 docs/FRAME.md 不存在（无归因）');
  }
  for (final String state in over) {
    // §15.4 四要素，按态定位。
    for (final String field in <String>['超时节点', '根因', '处置', '重跑门禁']) {
      final RegExp re = RegExp('$state[\\s\\S]{0,800}?$field');
      if (!re.hasMatch(doc)) {
        failures.add('$state 超预算（${medians[state]!.toStringAsFixed(2)}ms）但 FRAME.md 缺「$field」');
      }
    }
  }

  final bool ok = failures.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'states': medians.length,
      'budgetMs': budget,
      'worstState': worstState,
      'worstMs': double.parse(worstMs.toStringAsFixed(2)),
      'overBudget': over.length,
    },
    detail: ok
        ? 'R-AMP-16 十态实测中位耗时全部 ≤${budget.toStringAsFixed(0)}ms'
            '（最贵 $worstState ${worstMs.toStringAsFixed(2)}ms，采样 9 次取中位、预热 3 次）'
        : failures.take(4).join('; '),
  );
}
