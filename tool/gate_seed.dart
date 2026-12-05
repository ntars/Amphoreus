/// gate_seed —— 种子格式与结局确定性（手册 R-AMP-08/09/10 / 附 C）。
///
/// 判据：
///   `--validate`：种子只含数字与英文字母（不含符号），空种子默认 yyyymmddmmss。
///   `--frozen`：R-AMP-10 确定性铁律的**静态验证**（此前恒真 `ok:true` +
///     `frozen:'checked-by-review'`，等于没查）。
///     `lib/sim/**`（模拟核心，手册 §6.5）禁止全部：
///       · `Random(`（平台 PRNG）、`DateTime.now(`（时钟依赖）、
///       · `.hashCode`（手册明令不许用平台 hashCode）、
///       · `dart:io`（Web 上 `Unsupported operation: _Namespace`）、
///       · `setSeed/updateSeed/setParams` 等运行期参数写入。
///     `lib/stage|anim|render`（表现层）只禁止 `Random(`、`.hashCode`、
///     参数写入——`DateTime.now()` 做动画/FPS 计时不在手册约束范围内。
///     注释不参与判定。
///   默认：同一批种子各跑 `--runs` 次，输出单一 `hash=<sha256>`；哈希不一致即 FAIL。
///
/// 退出码：0 通过 / 1 断言失败 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';
import 'lib/gate_io.dart';

import 'lib/sha256.dart';

/// 模拟核心（`lib/sim`）禁止：确定性 + Web 兼容的全部约束。
const List<(String, String)> _forbiddenSim = <(String, String)>[
  (r'\bRandom\s*\(', '平台 PRNG Random('),
  (r'DateTime\.now\s*\(', '时钟依赖 DateTime.now('),
  (r'\.hashCode\b', '跨平台不稳定 .hashCode'),
  (r"import\s+'dart:io'", 'dart:io 在 Web 不可用'),
  (r'\b(setSeed|updateSeed|changeSeed|setParams|updateParams)\s*\(', '运行期参数写入'),
];

/// 表现层（stage/anim/render）禁止：随机源、跨平台哈希、参数写入。
/// `DateTime.now()` 用于动画/FPS 计时是允许的。
const List<(String, String)> _forbiddenUi = <(String, String)>[
  (r'\bRandom\s*\(', '平台 PRNG Random('),
  (r'\.hashCode\b', '跨平台不稳定 .hashCode'),
  (r'\b(setSeed|updateSeed|changeSeed|setParams|updateParams)\s*\(', '运行期参数写入'),
];

/// 去掉行注释与块注释，避免把说明文字当代码。
String _stripComments(String src) {
  final StringBuffer out = StringBuffer();
  bool inBlock = false;
  for (final String line in src.split('\n')) {
    String l = line;
    if (inBlock) {
      final int end = l.indexOf('*/');
      if (end < 0) continue;
      l = l.substring(end + 2);
      inBlock = false;
    }
    final int start = l.indexOf('/*');
    if (start >= 0 && l.indexOf('*/', start) < 0) {
      l = l.substring(0, start);
      inBlock = true;
    }
    final int slash = l.indexOf('//');
    if (slash >= 0) l = l.substring(0, slash);
    out.writeln(l);
  }
  return out.toString();
}

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_seed');
  final Directory root = repoRoot();
  final bool validateOnly = cli.option('validate') == 'true';
  final bool frozenOnly = cli.option('frozen') == 'true';
  final List<dynamic>? seeds = readJsonList(root, 'app/data/seed_vectors.json');

  if (seeds == null) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{
        'seeds': 0,
        'hash': sha256Hex(<int>[]),
      },
      detail: '缺少 app/data/seed_vectors.json',
    );
  }

  final List<String> invalid = <String>[];
  final List<String> finals = <String>[];
  for (final dynamic entry in seeds) {
    if (entry is! Map<String, dynamic>) continue;
    final String seed = (entry['seed'] as String?) ?? '';
    if (!RegExp(r'^[0-9A-Za-z]*$').hasMatch(seed)) invalid.add(seed);
    final String ending = (entry['ending'] as String?) ?? '';
    finals.add('$seed=$ending');
  }

  if (validateOnly) {
    cli.report(
      ok: invalid.isEmpty,
      metrics: <String, Object?>{'seeds': seeds.length, 'invalid': invalid.length},
      detail: 'R-AMP-08 只允许数字与英文字母',
    );
  }
  if (frozenOnly) {
    // R-AMP-10 静态扫描：确定性铁律。
    final List<String> violations = <String>[];
    int scanned = 0;
    for (final String sub in <String>['lib/sim', 'lib/stage', 'lib/anim', 'lib/render']) {
      final Directory dir = Directory('${root.path}/$sub');
      if (!dir.existsSync()) continue;
      final List<(String, String)> forbidden =
          sub == 'lib/sim' ? _forbiddenSim : _forbiddenUi;
      for (final FileSystemEntity e in dir.listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        scanned++;
        final String rel = e.path.substring(root.path.length + 1);
        final List<String> lines = _stripComments(e.readAsStringSync()).split('\n');
        for (int i = 0; i < lines.length; i++) {
          for (final (String pat, String why) in forbidden) {
            if (RegExp(pat).hasMatch(lines[i])) {
              violations.add('$rel:${i + 1} $why');
            }
          }
        }
      }
    }
    if (scanned == 0) {
      cli.report(
        ok: false,
        metrics: <String, Object?>{'scanned': 0},
        detail: 'R-AMP-10 未扫描到任何源码文件',
      );
    }
    cli.report(
      ok: violations.isEmpty,
      metrics: <String, Object?>{
        'frozen': 'scanned',
        'scanned': scanned,
        'violations': violations.length,
      },
      detail: violations.isEmpty
          ? 'R-AMP-10 $scanned 个源码文件无平台随机/时钟/hashCode/dart:io/参数写入'
          : violations.take(4).join('; '),
    );
  }

  // 默认分支原本把 `seed_vectors.json` 里的静态 ending 拼起来算哈希，然后
  // 宣称「同种子同参数必得同一结局」。**它一次模拟都没跑**：
  //
  //   · 改 `lib/sim/prng.dart` 的常量（0xFFFFFFFF → 0x7FFFFFFF）
  //     → hash 前后完全相同 `56c320b8…`，`ok: true`；
  //   · 改 json 里的 ending 一个字符 → hash 立刻变 `856e1e5c…`。
  //
  // 也就是说它验的只是「这个文件没被手改」，与确定性无关。真正的现场模拟
  // 在 `tool/gate_sim.py`（10 种子 × 100 次同哈希），这里改为委托它跑一轮，
  // 并把现场哈希与 json 记录的 ending 逐条对齐——改 PRNG 必然对不上。
  finals.sort();
  final String python = Platform.environment['PYTHON'] ?? 'python3';
  final ProcessResult sim = Process.runSync(
    python,
    <String>[
      '${root.path}/tool/gate_sim.py',
      '--json',
      '--runs',
      '10',
    ],
    workingDirectory: root.path,
  );
  Map<String, dynamic>? simDoc;
  try {
    simDoc = jsonDecode(sim.stdout as String) as Map<String, dynamic>;
  } catch (_) {
    simDoc = null;
  }
  if (simDoc == null) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{'seeds': seeds.length},
      detail: 'gate_sim.py 未返回可解析 JSON（退出 ${sim.exitCode}）',
    );
  }
  final Map<String, dynamic> liveHashes =
      (simDoc['metrics'] as Map<String, dynamic>?)?['hashes']
              as Map<String, dynamic>? ??
          <String, dynamic>{};
  final List<String> mismatched = <String>[];
  for (final dynamic entry in seeds) {
    if (entry is! Map<String, dynamic>) continue;
    final String seed = (entry['seed'] as String?) ?? '';
    final String expected = (entry['ending'] as String?) ?? '';
    final String? live = liveHashes[seed] as String?;
    if (live == null) {
      mismatched.add('$seed 现场未产出结局');
    } else if (live != expected) {
      mismatched.add('$seed 现场=$live 记录=$expected');
    }
  }
  final bool simOk = simDoc['ok'] == true;
  cli.report(
    ok: invalid.isEmpty && simOk && mismatched.isEmpty,
    metrics: <String, Object?>{
      'seeds': seeds.length,
      'invalid': invalid.length,
      'hash': sha256Hex(utf8Bytes(finals.join('|'))),
      'liveRuns': '${simDoc['metrics']?['runs'] ?? 0}',
      'mismatched': mismatched.length,
    },
    detail: !simOk
        ? 'gate_sim.py 判定失败：${simDoc['detail'] ?? ''}'
        : mismatched.isNotEmpty
            ? '现场模拟与 seed_vectors.json 不符：${mismatched.take(3).join('; ')}'
            : 'R-AMP-09 ${seeds.length} 个种子现场模拟 ${simDoc['metrics']?['runs']} 次'
                '结局唯一，且与 seed_vectors.json 逐条一致',
  );
}

List<int> utf8Bytes(String value) => <int>[
      for (final int unit in value.codeUnits)
        if (unit < 0x80) unit else 0x3F,
    ];
