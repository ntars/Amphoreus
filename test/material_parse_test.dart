import 'dart:convert';
import 'dart:io';

import 'package:amphoreus/data/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 材质解析测试（手册 T-M1-05）：34 个材质，每个必须定级 A/B/C。
void main() {
  final Directory root = Directory.current;
  final Directory materialDir = Directory('${root.path}/app/data/materials');

  late final Map<String, dynamic> gradesJson =
      jsonDecode(File('${root.path}/app/data/material_grades.json').readAsStringSync())
          as Map<String, dynamic>;
  late final Map<String, dynamic> grades = gradesJson['grades'] as Map<String, dynamic>;

  late final List<MaterialDoc> materials = <MaterialDoc>[
    for (final File file in materialDir.listSync().whereType<File>().where(
          (File f) => f.path.endsWith('.json'),
        ))
      () {
        final Map<String, dynamic> json =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final String name = json['name'] as String;
        final Map<String, dynamic>? grade = grades[name] as Map<String, dynamic>?;
        expect(grade, isNotNull, reason: '$name 没有等级');
        return MaterialDoc.fromJson(
          json,
          grade: parseGrade(grade!['grade']),
          gradeReason: grade['reason'] as String? ?? '',
        );
      }(),
  ];

  test('材质数 = 34', () {
    expect(materials.length, 34);
    expect(materials.map((MaterialDoc m) => m.name).toSet().length, 34);
  });

  test('每个材质都有 A/B/C 等级，且 C 级必须写理由', () {
    for (final MaterialDoc material in materials) {
      expect(<String>{'A', 'B', 'C'}, contains(material.gradeLetter));
      expect(material.gradeReason.trim(), isNotEmpty,
          reason: '${material.name} 缺等级理由');
      if (material.needsWebGlReason) {
        expect(material.gradeReason, contains('未使用 WebGL'),
            reason: '${material.name} 是 C 级但没写未用 WebGL 的原因');
      }
    }
  });

  test('8 类材质全部有实现路径', () {
    const List<String> required = <String>[
      'Glitch',
      'Scanline',
      'UVMove',
      'Glow',
      'Ring',
      'Flow',
      'Dissolve',
      'OneChannel',
    ];
    final Set<String> kinds = materials.map((MaterialDoc m) => m.kind).toSet();
    for (final String kind in required) {
      expect(kinds, contains(kind), reason: '缺 $kind 类材质');
    }
  });

  test('colors 的四元组完整，textures 的 scale/offset 都是二元组', () {
    for (final MaterialDoc material in materials) {
      for (final MapEntry<String, Color4> entry in material.colors.entries) {
        final Color4 color = entry.value;
        expect(<double>[color.r, color.g, color.b, color.a].every((double v) => v.isFinite),
            isTrue,
            reason: '${material.name} ${entry.key} 分量非有限数');
        // 注意：colors 里的四元组不一定是颜色，`_MaskSpeed` 这类是通用向量，
        // 分量可以 >1（实测 a=2.0），所以只校验有限数，不校验 0..1。
      }
      for (final MapEntry<String, TextureTiling> entry in material.textures.entries) {
        expect(entry.value.scaleX.isFinite && entry.value.scaleY.isFinite, isTrue);
      }
    }
  });

  test('等级分布与 kind 对齐（同 kind 同等级）', () {
    final Map<String, Set<String>> byKind = <String, Set<String>>{};
    for (final MaterialDoc material in materials) {
      (byKind[material.kind] ??= <String>{}).add(material.gradeLetter);
    }
    for (final MapEntry<String, Set<String>> entry in byKind.entries) {
      expect(entry.value.length, 1,
          reason: '${entry.key} 类等级不一致：${entry.value}');
    }
  });
}
