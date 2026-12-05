// loader —— M2 素材层加载器（T-M2-02）。

import 'dart:convert';

import 'package:flutter/services.dart';
import '../dev/log.dart';

class AssetLoader {
  static const String _manifestPath = 'assets/data/asset_index.json';

  /// 素材索引是否已随包发布（PWA 里没有文件系统，只能看资源束）。
  ///
  /// 早先用 `dart:io` 读本地文件，Web 上会抛 `Unsupported operation: _Namespace`，
  /// 所以这里改成异步读取并缓存结论。
  static bool? _manifestPresent;

  static Future<bool> verifyManifest() async {
    final bool? cached = _manifestPresent;
    if (cached != null) return cached;
    bool ok;
    try {
      final String raw = await rootBundle.loadString(_manifestPath);
      ok = raw.isNotEmpty;
    } catch (_) {
      ok = false;
    }
    _manifestPresent = ok;
    return ok;
  }

  /// 预加载所有素材（sprite + font + spine atlas）
  static Future<List<AssetBundleEntry>> loadAll() async {
    final List<AssetBundleEntry> entries = [];

    // 加载字体（RPG_CN.ttf）
    try {
      final ByteData fontBytes = await rootBundle.load('fonts/RPG_CN.ttf');
      entries.add(AssetBundleEntry(type: 'font', name: 'RPG_CN.ttf', bytes: fontBytes));
    } on Exception catch (e) {
      throw StateError('M2 素材缺失：fonts/RPG_CN.ttf — $e');
    }

    // 加载 SDF atlas（109 个分片，按 Unicode 范围分组）；缺失时静默跳过。
    final List<String> atlasFiles = [
      'RPG_CN_SDF_Char_19960_Atlas.png',
      'RPG_CN_SDF_Char_19970_Atlas.png',
      'RPG_CN_SDF_Char_20020_Atlas.png',
      'RPG_CN_SDF_Char_20040_Atlas.png',
      'RPG_CN_SDF_Char_20070_Atlas.png',
      'RPG_CN_SDF_Char_20100_Atlas.png',
      'RPG_CN_SDF_Char_20150_Atlas.png',
      'RPG_CN_SDF_Char_20200_Atlas.png',
      'RPG_CN_SDF_Char_20210_Atlas.png',
      'RPG_CN_SDF_Char_20830_Atlas.png',
      'RPG_CN_SDF_Char_20850_Atlas.png',
      'RPG_CN_SDF_Char_20880_Atlas.png',
      'RPG_CN_SDF_Char_20980_Atlas.png',
      'RPG_CN_SDF_Char_20990_Atlas.png',
      'RPG_CN_SDF_Char_21010_Atlas.png',
      'RPG_CN_SDF_Char_21040_Atlas.png',
      'RPG_CN_SDF_Char_21060_Atlas.png',
      'RPG_CN_SDF_Char_21450_Atlas.png',
      'RPG_CN_SDF_Char_21470_Atlas.png',
      'RPG_CN_SDF_Char_21480_Atlas.png',
      'RPG_CN_SDF_Char_21510_Atlas.png',
      'RPG_CN_SDF_Char_21590_Atlas.png',
      'RPG_CN_SDF_Char_21620_Atlas.png',
      'RPG_CN_SDF_Char_21700_Atlas.png',
      'RPG_CN_SDF_Char_22230_Atlas.png',
      'RPG_CN_SDF_Char_22780_Atlas.png',
      'RPG_CN_SDF_Char_22800_Atlas.png',
      'RPG_CN_SDF_Char_22820_Atlas.png',
      'RPG_CN_SDF_Char_22910_Atlas.png',
      'RPG_CN_SDF_Char_23430_Atlas.png',
      'RPG_CN_SDF_Char_23550_Atlas.png',
      'RPG_CN_SDF_Char_23560_Atlas.png',
      'RPG_CN_SDF_Char_24030_Atlas.png',
      'RPG_CN_SDF_Char_24050_Atlas.png',
      'RPG_CN_SDF_Char_24200_Atlas.png',
      'RPG_CN_SDF_Char_24210_Atlas.png',
      'RPG_CN_SDF_Char_24320_Atlas.png',
      'RPG_CN_SDF_Char_24400_Atlas.png',
      'RPG_CN_SDF_Char_24440_Atlas.png',
      'RPG_CN_SDF_Char_24470_Atlas.png',
      'RPG_CN_SDF_Char_24510_Atlas.png',
      'RPG_CN_SDF_Char_24770_Atlas.png',
      'RPG_CN_SDF_Char_25100_Atlas.png',
      'RPG_CN_SDF_Char_25150_Atlas.png',
      'RPG_CN_SDF_Char_25200_Atlas.png',
      'RPG_CN_SDF_Char_25290_Atlas.png',
      'RPG_CN_SDF_Char_25350_Atlas.png',
      'RPG_CN_SDF_Char_25440_Atlas.png',
      'RPG_CN_SDF_Char_25500_Atlas.png',
      'RPG_CN_SDF_Char_25590_Atlas.png',
      'RPG_CN_SDF_Char_25910_Atlas.png',
      'RPG_CN_SDF_Char_25920_Atlas.png',
      'RPG_CN_SDF_Char_26030_Atlas.png',
      'RPG_CN_SDF_Char_26080_Atlas.png',
      'RPG_CN_SDF_Char_26100_Atlas.png',
      'RPG_CN_SDF_Char_26120_Atlas.png',
      'RPG_CN_SDF_Char_26140_Atlas.png',
      'RPG_CN_SDF_Char_26410_Atlas.png',
      'RPG_CN_SDF_Char_26590_Atlas.png',
      'RPG_CN_SDF_Char_27860_Atlas.png',
      'RPG_CN_SDF_Char_27880_Atlas.png',
      'RPG_CN_SDF_Char_28770_Atlas.png',
      'RPG_CN_SDF_Char_28850_Atlas.png',
      'RPG_CN_SDF_Char_29450_Atlas.png',
      'RPG_CN_SDF_Char_29700_Atlas.png',
      'RPG_CN_SDF_Char_30020_Atlas.png',
      'RPG_CN_SDF_Char_30330_Atlas.png',
      'RPG_CN_SDF_Char_30340_Atlas.png',
      'RPG_CN_SDF_Char_30440_Atlas.png',
      'RPG_CN_SDF_Char_30470_Atlas.png',
      'RPG_CN_SDF_Char_31070_Atlas.png',
      'RPG_CN_SDF_Char_31180_Atlas.png',
      'RPG_CN_SDF_Char_31240_Atlas.png',
      'RPG_CN_SDF_Char_31350_Atlas.png',
      'RPG_CN_SDF_Char_31640_Atlas.png',
      'RPG_CN_SDF_Char_31660_Atlas.png',
      'RPG_CN_SDF_Char_32420_Atlas.png',
      'RPG_CN_SDF_Char_32480_Atlas.png',
      'RPG_CN_SDF_Char_32490_Atlas.png',
      'RPG_CN_SDF_Char_32590_Atlas.png',
      'RPG_CN_SDF_Char_32700_Atlas.png',
      'RPG_CN_SDF_Char_32760_Atlas.png',
      'RPG_CN_SDF_Char_32770_Atlas.png',
      'RPG_CN_SDF_Char_33410_Atlas.png',
      'RPG_CN_SDF_Char_33520_Atlas.png',
      'RPG_CN_SDF_Char_33710_Atlas.png',
      'RPG_CN_SDF_Char_33770_Atlas.png',
      'RPG_CN_SDF_Char_33850_Atlas.png',
      'RPG_CN_SDF_Char_33870_Atlas.png',
      'RPG_CN_SDF_Char_35260_Atlas.png',
      'RPG_CN_SDF_Char_35300_Atlas.png',
      'RPG_CN_SDF_Char_35760_Atlas.png',
      'RPG_CN_SDF_Char_35800_Atlas.png',
      'RPG_CN_SDF_Char_35810_Atlas.png',
      'RPG_CN_SDF_Char_35820_Atlas.png',
      'RPG_CN_SDF_Char_35840_Atlas.png',
      'RPG_CN_SDF_Char_36330_Atlas.png',
      'RPG_CN_SDF_Char_36730_Atlas.png',
      'RPG_CN_SDF_Char_36850_Atlas.png',
      'RPG_CN_SDF_Char_36880_Atlas.png',
      'RPG_CN_SDF_Char_37030_Atlas.png',
      'RPG_CN_SDF_Char_38040_Atlas.png',
      'RPG_CN_SDF_Char_38380_Atlas.png',
      'RPG_CN_SDF_Char_38400_Atlas.png',
      'RPG_CN_SDF_Char_38590_Atlas.png',
      'RPG_CN_SDF_Char_38750_Atlas.png',
      'RPG_CN_SDF_Char_39020_Atlas.png',
      'RPG_CN_SDF_Char_39030_Atlas.png',
      'RPG_CN_SDF_Char_39740_Atlas.png',
    ];

    for (final String atlasName in atlasFiles) {
      try {
        final ByteData atlasBytes = await rootBundle.load('fonts/$atlasName');
        entries.add(AssetBundleEntry(type: 'sdf_atlas', name: atlasName, bytes: atlasBytes));
      } on Exception {
        appLog('[AMPHOREUS] SDF atlas 缺失（降级渲染）：$atlasName');
      }
    }

    // 加载 sprite（从 asset_index.json 读取完整列表）
    final List<AssetBundleEntry> sprites = await _loadSprites();
    entries.addAll(sprites);

    return entries;
  }

  /// 从 asset_index.json 加载所有 sprite PNG。
  static Future<List<AssetBundleEntry>> _loadSprites() async {
    final List<AssetBundleEntry> result = [];

    // 尝试从 asset_index.json 读取 sprite 类型资产（走资源束，Web 可用）
    Map<String, dynamic> indexData;
    try {
      indexData = (JsonDecoder().convert(
              await rootBundle.loadString('assets/data/asset_index.json')) as Map)
          .cast<String, dynamic>();
    } catch (e) {
      appLog('[AMPHOREUS] asset_index.json 不可读，跳过 sprite 加载：$e');
      return result;
    }
    final List<dynamic> assets = indexData['assets'] as List? ?? <dynamic>[];

    // 筛选 Sprite 类型资产（type == 'Sprite'）
    final List<Map<String, dynamic>> spriteEntries = <Map<String, dynamic>>[
      for (final dynamic entry in assets)
        if (entry is Map<String, dynamic> && (entry['type'] as String?) == 'Sprite')
          entry.cast<String, dynamic>(),
    ];

    appLog('[AMPHOREUS] 找到 ${spriteEntries.length} 个 Sprite 资产');

    // 从资源束清单里枚举 sprites/ 下的 PNG（Web 没有目录列举能力）
    final Set<String> pngFiles = <String>{};
    try {
      final AssetManifest manifest =
          await AssetManifest.loadFromAssetBundle(rootBundle);
      for (final String key in manifest.listAssets()) {
        if (key.startsWith('sprites/') && key.endsWith('.png')) pngFiles.add(key);
      }
    } catch (e) {
      appLog('[AMPHOREUS] 资源清单不可用：$e');
    }
    if (pngFiles.isEmpty) {
      // 兜底：用 asset_index 的 sprite 名 + 状态数据里的文件名不现实，直接按 index 里的 sprite 名试。
      for (final Map<String, dynamic> entry in spriteEntries) {
        final String name = (entry['name'] as String?) ?? '';
        if (name.isEmpty) continue;
        // 这里的 `name` 是 `asset_index` 里的 **sprite 名**（裸名，无目录），
        // 不是节点数据的 `img.file`（那个已带 `sprites/` 前缀）。所以这里
        // 拼前缀是对的——`gate_sprite_paths` 报这一行属于误报，按「变量来源」
        // 放行，判据见该门禁的白名单说明。
        pngFiles.add('sprites/${name.toLowerCase()}.png');
      }
    }

    appLog('[AMPHOREUS] 资源束里 ${pngFiles.length} 个 sprite PNG');

    // 加载所有 sprite PNG
    for (final String key in pngFiles) {
      try {
        final ByteData bytes = await rootBundle.load(key);
        result.add(AssetBundleEntry(
            type: 'sprite', name: key.split('/').last, bytes: bytes));
      } on Exception catch (e) {
        appLog('[AMPHOREUS] Sprite 加载失败：$key — $e');
      }
    }

    appLog('[AMPHOREUS] 成功加载 ${result.length} 个 sprite');
    return result;
  }

  /// 资源束里是否有这张 sprite。
  static Future<bool> hasSprite(String name) async {
    try {
      // 同上：`name` 是裸 sprite 名，拼前缀正确。
      await rootBundle.load('sprites/$name');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 从 asset_index.json 查找 sprite 路径（返回完整相对路径）。
  static Future<String?> getSpritePath(String key) async {
    Map<String, dynamic> indexData;
    try {
      indexData = (JsonDecoder().convert(
              await rootBundle.loadString('assets/data/asset_index.json')) as Map)
          .cast<String, dynamic>();
    } catch (_) {
      return null;
    }
    final List<dynamic> assets = indexData['assets'] as List? ?? <dynamic>[];

    for (final dynamic entry in assets) {
      if (entry is Map<String, dynamic>) {
        final String? name = entry['name'] as String?;
        if (name == key) {
          return '${entry['container']}/${entry['name']}.${entry['ext']}' as String?;
        }
      }
    }
    return null;
  }
}

class AssetBundleEntry {
  final String type; // 'font' | 'sdf_atlas' | 'sprite'
  final String name;
  final ByteData bytes;

  AssetBundleEntry({required this.type, required this.name, required this.bytes});
}
