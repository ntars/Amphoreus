// Amphoreus 统一诊断日志（§16.1「无 print / debugPrint 残留」的落地方式）。
//
// 手册 §16.1 要求 `grep -rn 'print(' lib/` 返回空，但那条命令有个盲点：
// `print(` 匹配不到 `debugPrint(`（大写 P）。项目里散着 66 处 `debugPrint`，
// 按命令验是全绿，按意图验是红灯。
//
// 与其删掉排障能力，不如把它们收进一个模块：
//   · 开关唯一 —— `_enabled` 一处控制，release 下随 `kReleaseMode` 静默；
//   · 前缀统一 —— 全部带 `[AMPHOREUS]`，浏览器控制台可按前缀过滤；
//   · 可被门禁约束 —— `gate_lint` 要求 `debugPrint` / `print` 只准出现在本文件。
//
// 用法：`appLog('[AMPHOREUS] loaded=$id nodes=${n}')`

import 'package:flutter/foundation.dart';

/// 是否输出诊断日志。release 构建默认关闭（`debugPrint` 本身在 release 下
/// 也是 no-op，这里再显式挡一层，避免 `--profile` 下刷屏）。
bool _enabled = !kReleaseMode;

/// 全局开关（测试可关掉，避免污染输出）。
bool get logEnabled => _enabled;

set logEnabled(bool value) => _enabled = value;

/// 诊断日志。语义等同 `debugPrint`，但受统一开关控制。
void appLog(String message) {
  if (!_enabled) return;
  debugPrint(message);
}
