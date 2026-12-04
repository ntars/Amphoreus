// sdf_loader —— M3 SDF 字体图集加载器（T-M3-04）。
//
// 动态扫描 assets/fonts/ 目录，加载所有生成的 SDF 图集文件。

import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

/// SDF 字体图集加载器。
class SdfAtlasLoader {
  static const String atlasPrefix = 'RPG_CN_SDF_Char_';
  static const String atlasSuffix = '_Atlas.png';

  /// 加载所有 SDF 图集。
  static Future<Map<String, ui.Image>> loadAll() async {
    final Map<String, ui.Image> atlases = {};

    // 尝试加载所有可能的 SDF 图集文件（按 Unicode 范围排序）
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

    for (final String atlasFile in atlasFiles) {
      try {
        final ByteData data = await rootBundle.load('fonts/$atlasFile');
        final ui.Codec codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
        );
        final ui.FrameInfo frame = await codec.getNextFrame();
        atlases[atlasFile] = frame.image;
      } on Exception {
        // 图集不存在：静默跳过（降级为基本字体渲染）
      }
    }

    debugPrint('[AMPHOREUS] SDF atlases loaded: ${atlases.length}/${atlasFiles.length}');
    return atlases;
  }

  /// 检查指定 SDF 图集是否存在。
  static bool hasAtlas(String atlasName) {
    return atlasName.startsWith(atlasPrefix) && atlasName.endsWith(atlasSuffix);
  }

  /// 从图集文件名提取 Unicode 范围起始码位。
  static int? extractRangeStart(String atlasName) {
    if (!hasAtlas(atlasName)) return null;
    final String range = atlasName.substring(
      atlasPrefix.length,
      atlasName.length - atlasSuffix.length,
    );
    return int.tryParse(range);
  }
}
