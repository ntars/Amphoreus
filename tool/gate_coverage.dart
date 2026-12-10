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

/// 十态节点里 `img.material` 非空的比例。这是「材质挂到节点」的真实覆盖率，
/// 与「提取到多少条材质定义」是两回事。
(int, int) _materialBound(Directory root) {
  int bound = 0;
  int withImg = 0;
  final Directory dir = Directory('${root.path}/assets/data/states');
  if (!dir.existsSync()) return (0, 0);
  for (final FileSystemEntity f in dir.listSync()) {
    if (f is! File || !f.path.endsWith('.json')) continue;
    final Object? raw = jsonDecode(f.readAsStringSync());
    final List<dynamic> nodes = raw is Map
        ? (raw['nodes'] as List<dynamic>? ?? <dynamic>[])
        : (raw as List<dynamic>);
    for (final dynamic n in nodes) {
      if (n is! Map) continue;
      final Object? img = n['img'];
      if (img is! Map) continue;
      withImg++;
      final Object? m = img['material'];
      if (m is String && m.isNotEmpty) bound++;
    }
  }
  return (bound, withImg);
}

/// `asset_manifest.json` 与 `app/assets/sprites/` 的双向差集。
List<String> _manifestDrift(Directory root, Map<String, dynamic> manifest) {
  final Set<String> listed = <String>{
    for (final dynamic e in (manifest['sprites'] as List<dynamic>? ?? <dynamic>[]))
      if (e is String) File(e).uri.pathSegments.last,
  };
  final Set<String> onDisk = <String>{};
  final Directory dir = Directory('${root.path}/app/assets/sprites');
  if (dir.existsSync()) {
    for (final FileSystemEntity f in dir.listSync()) {
      if (f is File && f.path.endsWith('.png')) {
        onDisk.add(f.uri.pathSegments.last);
      }
    }
  }
  final List<String> out = <String>[];
  if ((manifest['totalSprites'] is num) &&
      (manifest['totalSprites'] as num).toInt() != listed.length) {
    out.add('totalSprites=${manifest['totalSprites']}!=${listed.length}');
  }
  final Set<String> notListed = onDisk.difference(listed);
  final Set<String> notOnDisk = listed.difference(onDisk);
  if (notListed.isNotEmpty) out.add('磁盘${notListed.length}个未登记');
  if (notOnDisk.isNotEmpty) out.add('登记${notOnDisk.length}个无文件');
  return out;
}

/// 十态实际引用的 sprite 里有素材的比例。这才是渲染用到的覆盖率。
(int, int) _spriteBound(Directory root, Map<String, dynamic> manifest) {
  final Set<String> have = <String>{
    for (final dynamic e in (manifest['sprites'] as List<dynamic>? ?? <dynamic>[]))
      if (e is String) File(e).uri.pathSegments.last,
  };
  final Set<String> need = <String>{};
  final Directory dir = Directory('${root.path}/assets/data/states');
  if (!dir.existsSync()) return (0, 0);
  for (final FileSystemEntity f in dir.listSync()) {
    if (f is! File || !f.path.endsWith('.json')) continue;
    final Object? raw = jsonDecode(f.readAsStringSync());
    final List<dynamic> nodes = raw is Map
        ? (raw['nodes'] as List<dynamic>? ?? <dynamic>[])
        : (raw as List<dynamic>);
    for (final dynamic n in nodes) {
      if (n is! Map) continue;
      final Object? img = n['img'];
      if (img is! Map) continue;
      final Object? file = img['file'];
      if (file is String && file.isNotEmpty) need.add(File(file).uri.pathSegments.last);
    }
  }
  final int hit = need.where(have.contains).length;
  return (hit, need.length);
}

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
  // `materialNum` 是**材质定义的提取条数**（`materials.json` 里 34 条带
  // floats/colors/textures/sha1 的真实定义），不是「十态节点里有多少节点
  // 用上了材质」。两者差得很远：节点侧引用数是 0（`img.material` 全为空）。
  // 之前只报 34/281 = 12.1%，名字叫 `materialPct`，读起来像覆盖率——实际
  // 覆盖（绑定）率是 0。这里两个都报，名字各自说真话。
  final int materialNum = materials.length;
  final (int, int) materialBound = _materialBound(root);
  // `spriteNum/spriteDen` 是**全局素材率**（项目里有 253 个 PNG / 游戏有 787 个
  // Sprite），跟渲染需求无关。十态实际引用 235 个，缺 0 个，真实满足率 100%。
  // 两个都报，名字各自说真话。
  final (int, int) spriteBound = _spriteBound(root, manifest);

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
  if (textureNum > textureDenReal) {
    texProblems.add('textureNum $textureNum > denominator $textureDenReal');
  }
  if (texExported >= 0 && texExported != textureNum) {
    texProblems.add('exported 条数 $texExported != numerator $textureNum');
  }
  // 四类必须分完分母：UI 有 / 字体有 / UI 缺 / 字体缺。少一类就会有资产
  // 从账上漏掉（`fontAtlas` 那 31 个正是这样被漏出来的）。
  final int texParts = textureNum +
      _intOf(texCounts['fontAtlas']) +
      _intOf(texCounts['missing']) +
      _intOf(texCounts['fontAtlasMissing']);
  if (texParts != textureDenReal) {
    texProblems.add('四类合计 $texParts != denominator $textureDenReal');
  }
  final int texUiMissing = (texCov['missingList'] as List<dynamic>?)?.length ?? -1;
  if (texUiMissing >= 0 && texUiMissing != _intOf(texCounts['missing'])) {
    texProblems.add('missingList 条数 $texUiMissing != counts.missing');
  }
  final double clipPct = _percent(clipNum, clipDen);
  final double spriteBoundPct = _percent(spriteBound.$1, spriteBound.$2);
  // `clipNum/clipDen` 是**清单登记率**：`asset_map.anims` 361 条 / `asset_index`
  // 371 条。它既不是「十态用到多少」（那是 `gate_anim_curves` 的
  // `clipsInSummary=83`），也不是「曲线对不对」（同门的 `coverage=47.0`）。
  // 三个量三个名字，别让 97.3% 冒充动画正确性。
  final String clipPctStr = _percent(clipNum, clipDen).toStringAsFixed(1);
  final double materialPct = _percent(materialNum, materialDen);
  final double materialBoundPct = _percent(materialBound.$1, materialBound.$2);
  final String materialPctStr = materialPct.toStringAsFixed(1);
  final String materialBoundStr = materialBoundPct.toStringAsFixed(1);

  const double spriteFloor = 30.0;
  const double clipFloor = 24.0;
  const double materialFloor = 12.0;

  final List<String> failures = <String>[];
  failures.addAll(texProblems);
  if (spritePct < spriteFloor) failures.add('sprite');
  if (clipPct < clipFloor) failures.add('anim');
  if (materialPct < materialFloor) failures.add('material');
  // manifest 必须与素材目录一致。`asset_manifest.json` 没有生成器（全仓库
  // 找不到写 `totalSprites` 的代码），长期停在 241 而目录里有 253——差的 12 个
  // 不在 manifest.sha256 里，也就逃过了构建期的完整性校验。
  final List<String> manDiff = _manifestDrift(root, manifest);
  if (manDiff.isNotEmpty) failures.add('manifest漂移 ${manDiff.join(',')}');
  // 防倒退：绑定率一旦非零，说明材质已经挂到节点上了，`docs/BLOCKED.md`
  // 里「节点 → 材质的关联」那条阻塞必须同时被拿掉。这里不是检查绑定率够
  // 不够，是检查文档有没有跟上实测——现在绑定率是 0，这条永远不触发，
  // 但等它变成非零的那天，忘了改文档会被抓住。
  if (materialBound.$1 > 0) {
    final File blocked = File('${root.path}/docs/BLOCKED.md');
    if (blocked.existsSync() &&
        blocked.readAsStringSync().contains('节点 → 材质的关联')) {
      failures.add('materialBound>0 但 BLOCKED 仍记着材质关联阻塞');
    }
  }

  cli.report(
    ok: failures.isEmpty,
    metrics: <String, Object?>{
      'total': _intOf(index['total']),
      'spriteDefNum': spriteNum,
      'spriteDefDen': spriteDen,
      'spriteBoundNum': spriteBound.$1,
      'spriteBoundDen': spriteBound.$2,
      'spriteBoundPct': spriteBoundPct.toStringAsFixed(1),
      'spritePct': spritePct.toStringAsFixed(1),
      'textureNum': textureNum,
      'textureDen': textureDenReal,
      'texturePct': texturePct.toStringAsFixed(1),
      'textureMissing': _intOf(texCounts['missing']),
      // 字体 SDF 图集单列：它们占 asset_index 的 Texture2D 名额，但没有一个像素
      // 是 UI 贴图（项目走 `RPG_CN.ttf` 直接渲染文字）。混进 numerator 会虚高
      // 4 个百分点，所以 `textureNum` 只算 UI 贴图。
      'textureFontAtlasNum': _intOf(texCounts['fontAtlas']),
      'textureFontAtlasMissing': _intOf(texCounts['fontAtlasMissing']),
      'clipDefNum': clipNum,
      'clipDefDen': clipDen,
      'clipDefPct': clipPctStr,
      'materialDefNum': materialNum,
      'materialDefDen': materialDen,
      'materialDefPct': materialPct.toStringAsFixed(1),
      'materialBoundNum': materialBound.$1,
      'materialBoundDen': materialBound.$2,
      'materialBoundPct': materialBoundPct.toStringAsFixed(1),
      'failed': failures.isEmpty ? '-' : failures.join(','),
    },
    detail: failures.isEmpty
        ? '§0.4 #13 M2/M5/M6 覆盖率全部达标；'
            'Texture2D $textureNum/$textureDenReal（${texturePct.toStringAsFixed(1)}%，差集见 texture_coverage.json）；'
            '材质定义 $materialNum/$materialDen（$materialPctStr%），'
            '材质**绑定** ${materialBound.$1}/${materialBound.$2}（$materialBoundStr%，'
            '已知阻塞：m_Material 是 IL2CPP 脚本字段；global-metadata.dat 已找到，待转 typetree/dummy）'
        : '§0.4 #13 覆盖率低于声明值：${failures.join(',')}',
  );
}
