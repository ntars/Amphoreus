/// seed —— 种子解析与字符集校验（R-AMP-08 / 手册附 C.1）。
///
/// 规则：只允许 0-9 A-Z a-z，长度 1–64，禁止任何符号（A-4 同 Minecraft）。
/// 未提供时默认 `yyyymmddmmss`。校验失败必须拒绝，不许静默清洗。
library;

final RegExp _seedPattern = RegExp(r'^[0-9A-Za-z]{1,64}$');

/// 校验种子，返回错误信息；合法返回 null。
String? validateSeed(String seed) {
  if (seed.isEmpty) return '种子不能为空（未提供应使用默认 yyyymmddmmss）';
  if (seed.length > 64) return '种子最长 64 字符';
  if (!_seedPattern.hasMatch(seed)) return '种子只能包含数字和英文字母';
  return null;
}

/// 种子是否合法。
bool isValidSeed(String seed) => _seedPattern.hasMatch(seed);

/// 默认种子：yyyymmddmmss（14 位）。调用方传入 UTC 时间分量。
String defaultSeed({
  required int year,
  required int month,
  required int day,
  required int hour,
  required int minute,
  required int second,
}) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '$year${two(month)}${two(day)}${two(hour)}${two(minute)}${two(second)}';
}
