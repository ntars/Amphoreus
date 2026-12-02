/// font_verify —— M2 素材层字体验证脚本（T-M2-04）。
///
/// 检查 `assets/fonts/` 中是否存在 RPG_CN.ttf 及 8 个 SDF atlas PNG。
/// 输出每个字体的文件大小、尺寸（SDF）、是否存在。
///
/// 退出码：0 通过 / 1 有缺失字体

import 'dart:io';

void main(List<String> args) {
  final Directory fontsDir = Directory('assets/fonts');

  if (!fontsDir.existsSync()) {
    stderr.writeln('FAIL font_verify assets/fonts/ 不存在');
    exit(2);
  }

  // 检查 RPG_CN.ttf
  final File ttfFile = File('${fontsDir.path}/RPG_CN.ttf');
  if (ttfFile.existsSync()) {
    stdout.writeln('FONT RPG_CN.ttf exists=${ttfFile.lengthSync()} bytes');
  } else {
    stderr.writeln('FAIL font_verify RPG_CN.ttf 缺失');
    exit(1);
  }

  // 检查 SDF atlas（8 个分片：300, 310, ..., 370）
  int sdfCount = 0;
  for (int i = 300; i <= 370; i += 10) {
    final String atlasName = 'RPG_CN_SDF_TarotBook_${i}0_Atlas.png';
    final File atlasFile = File('${fontsDir.path}/$atlasName');
    if (atlasFile.existsSync()) {
      stdout.writeln('SDF $atlasName exists=${atlasFile.lengthSync()} bytes');
      sdfCount++;
    } else {
      stderr.writeln('FAIL font_verify $atlasName 缺失');
      exit(1);
    }
  }

  stdout.writeln('PASS font_verify ttf=1 sdf=$sdfCount');
  exit(0);
}
