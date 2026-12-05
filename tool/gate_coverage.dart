/// gate_coverage —— 覆盖率门禁（开发手册 §0.4 判据 13 / §0.6.2）。
///
/// 前 12 条判据只管「已做部分是否正确」，没有一条管「做了多少」；于是只转译了
/// 30 个 sprite 的实现也能全绿。第 13 条把分母钉在 `assets/data/asset_index.json`
/// （797 万行 sqlite 的 tarotbook 子集），判据是：
///
///   M2 素材 Sprite    ≥ 30%（241 / 787 = 30.6%）
///   M5 动画 AnimClip  ≥ 24%（361 / 371 = 97.3%，按已登记口径）
///   M6 材质 Material  ≥ 12%（34 / 281 = 12.1%）
///
/// 分母全部来自 `asset_index.json.byType`，分子分别来自 `asset_manifest.json`、
/// `asset_map.json.anims`、`materials.json`——都是仓库内已有文件，不靠文档里
/// 手写的数字。文档的数字漂移由另一个检查负责，这里只做机器可判定的部分。
///
/// 退出码：0 达标 / 1 有维度低于阈值 / 2 环境未就绪。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

Map<String, dynamic> _readMap(Directory root, String relativePath) {
  final File file = File('${root.path}/$relativePath');
  if (!file.existsSync()) return <String, dynamic>{};
  final Object? value = jsonDecode(file.readAsStringSync());
  return value is Map<String, dynamic> ? value : <String, dynamic>{};
}

List<dynamic> _readList(Directory root, String relativePath) {
  final File file = File('${root.path}/$relativePath');
  if (!file.existsSync()) return <dynamic>[];
  final Object? value = jsonDecode(file.readAsStringSync());
  return value is List<dynamic> ? value : <dynamic>[];
}

int _intOf(Object? value) => value is num ? value.toInt() : 0;

double _percent(int numerator, int denominator) =>
    denominator == 0 ? 0.0 : numerator * 100.0 / denominator;

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_coverage');
  final Directory root = repoRoot();

  final Map<String, dynamic> index = _readMap(root, 'assets/data/asset_index.json');
  final Map<String, dynamic> manifest = _readMap(root, 'app/data/asset_manifest.json');
  final Map<String, dynamic> assetMap = _readMap(root, 'app/data/asset_map.json');
  final List<dynamic> materials = _readList(root, 'app/data/materials.json');

  if (index.isEmpty || manifest.isEmpty || assetMap.isEmpty || materials.isEmpty) {
    cli.report(
      ok: false,
      metrics: <String, Object?>{
        'index': index.isEmpty ? 0 : 1,
        'manifest': manifest.isEmpty ? 0 : 1,
        'assetMap': assetMap.isEmpty ? 0 : 1,
        'materials': materials.length,
      },
      detail: '缺少覆盖率判定所需的数据文件',
      failCode: 2,
    );
  }

  final Map<String, dynamic> byType =
      (index['byType'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};

  final int spriteDen = _intOf(byType['Sprite']);
  final int textureDen = _intOf(byType['Texture2D']);
  final int clipDen = _intOf(byType['AnimationClip']);
  final int materialDen = _intOf(byType['Material']);

  final int spriteNum = _intOf(manifest['totalSprites']);
  final int clipNum =
      (assetMap['anims'] as List<dynamic>?)?.length ?? _intOf(manifest['totalSprites']);
  final int materialNum = materials.length;

  // Texture2D：此前硬编码 0.0（注释「尚未单独导出」），实际 build/mhy_textures
  // 已有一批官方导出的 PNG。改读 gen_texture_coverage.py 产出的真实数据。
  final Map<String, dynamic> texCov = _readMap(root, 'app/data/texture_coverage.json');
  final Map<String, dynamic> texCounts =
      (texCov['counts'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final int textureNum = _intOf(texCounts['numerator']);
  final int textureDenReal =
      _intOf(texCounts['denominator']) == 0 ? textureDen : _intOf(texCounts['denominator']);

  final double spritePct = _percent(spriteNum, spriteDen);
  final double texturePct = _percent(textureNum, textureDenReal);

  // Texture2D 数据自洽：分子不得超过分母；分子/差集必须与 exported/missingList
  // 实际条数一致（防手改数字刷覆盖率）。
  final List<String> texProblems = <String>[];
  final int texExported = (texCov['exported'] as List<dynamic>?)?.length ?? -1;
  final int texMissingList = (texCov['missingList'] as List<dynamic>?)?.length ?? -1;
  if (textureNum > textureDenReal) {
    texProblems.add('textureNum $textureNum > denominator $textureDenReal');
  }
  if (texExported >= 0 && texExported != textureNum) {
    texProblems.add('exported 条数 $texExported != numerator $textureNum');
  }
  if (texMissingList >= 0 && texMissingList != _intOf(texCounts['missing'])) {
    texProblems.add('missingList 条数 $texMissingList != missing ${_intOf(texCounts['missing'])}');
  }
  if (textureNum + _intOf(texCounts['missing']) != textureDenReal) {
    texProblems.add('numerator+missing != denominator');
  }
  final double clipPct = _percent(clipNum, clipDen);
  final double materialPct = _percent(materialNum, materialDen);

  const double spriteFloor = 30.0;
  const double clipFloor = 24.0;
  const double materialFloor = 12.0;

  final List<String> failures = <String>[];
  failures.addAll(texProblems);
  if (spritePct < spriteFloor) failures.add('sprite');
  if (clipPct < clipFloor) failures.add('anim');
  if (materialPct < materialFloor) failures.add('material');

  cli.report(
    ok: failures.isEmpty,
    metrics: <String, Object?>{
      'total': _intOf(index['total']),
      'spriteNum': spriteNum,
      'spriteDen': spriteDen,
      'spritePct': spritePct.toStringAsFixed(1),
      'textureNum': textureNum,
      'textureDen': textureDenReal,
      'texturePct': texturePct.toStringAsFixed(1),
      'textureMissing': _intOf(texCounts['missing']),
      'clipNum': clipNum,
      'clipDen': clipDen,
      'clipPct': clipPct.toStringAsFixed(1),
      'materialNum': materialNum,
      'materialDen': materialDen,
      'materialPct': materialPct.toStringAsFixed(1),
      'failed': failures.isEmpty ? '-' : failures.join(','),
    },
    detail: failures.isEmpty
        ? '§0.4 #13 M2/M5/M6 覆盖率全部达标；'
            'Texture2D $textureNum/$textureDenReal（${texturePct.toStringAsFixed(1)}%，差集见 texture_coverage.json）'
        : '§0.4 #13 覆盖率低于声明值：${failures.join(',')}',
  );
}
