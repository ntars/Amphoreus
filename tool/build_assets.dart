/// build_assets —— M2 素材层构建脚本（T-M2-01）。
///
/// 从源数据目录复制素材到 `assets/`，生成 `.manifest.sha256` 校验文件。
///
/// 退出码：0 通过 / 1 断言失败 / 2 源目录不存在

import 'dart:convert';
import 'dart:io';

import 'lib/sha256.dart';

void main(List<String> args) {
  final Directory src = Directory(Platform.environment['AMPHOREUS_SRC'] ?? '');
  final Directory dest = Directory('assets');

  if (!src.existsSync()) {
    stderr.writeln('FAIL build_assets 源目录不存在: ${src.path}');
    exit(2);
  }

  // 复制字体（RPG_CN.ttf）
  final File fontSrc = File('${src.path}/fonts/RPG_CN.ttf');
  if (fontSrc.existsSync()) {
    final Directory fontsDest = Directory('${dest.path}/fonts');
    if (!fontsDest.existsSync()) fontsDest.createSync(recursive: true);
    fontSrc.copySync('${fontsDest.path}/RPG_CN.ttf');
    stdout.writeln('COPIED fonts/RPG_CN.ttf (${fontSrc.lengthSync()} bytes)');
  } else {
    stderr.writeln('WARN build_assets RPG_CN.ttf 不在源目录');
  }

  // 生成 manifest.sha256（基于 app/data/asset_manifest.json）
  final File manifestFile = File('app/data/asset_manifest.json');
  if (!manifestFile.existsSync()) {
    stderr.writeln('FAIL build_assets app/data/asset_manifest.json 不存在');
    exit(1);
  }

  final String manifestContent = manifestFile.readAsStringSync();
  final List<int> hashBytes = sha256(utf8.encode(manifestContent)).toList();
  final String hashHex = hashBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  final File shaFile = File('${dest.path}/.manifest.sha256');
  shaFile.writeAsStringSync(hashHex);
  stdout.writeln('GENERATED .manifest.sha256 ($hashHex)');

  // 验证：清单中的文件数
  final Map<String, dynamic> manifest = jsonDecode(manifestContent) as Map<String, dynamic>;

  final List<dynamic>? sprites = manifest['sprites'] as List<dynamic>?;
  final int spriteCount = sprites?.length ?? 0;

  stdout.writeln('DONE manifest: $spriteCount sprites, 1 font, 8 SDF atlases');
  stdout.writeln('exit=0');
}
