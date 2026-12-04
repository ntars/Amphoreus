/// 材质数据模型（手册 T-M1-05）。
///
/// 命名避开 Flutter 的 `Material` widget：这里是 Unity 材质 dump，不是设计系统。
/// 等级来自 `app/data/material_grades.json`（M1-05 定级，M6 复审）：
/// A = 逐像素等价，B = 可近似且差异可量化，C = 不可等价实现并附理由。
library;

enum MaterialGrade { a, b, c }

MaterialGrade parseGrade(Object? raw) {
  switch (raw) {
    case 'A':
    case 'a':
      return MaterialGrade.a;
    case 'B':
    case 'b':
      return MaterialGrade.b;
    case 'C':
    case 'c':
      return MaterialGrade.c;
  }
  throw FormatException('未知材质等级：$raw（只接受 A/B/C）');
}

/// Unity `Color` 的 RGBA 分量。
class Color4 {
  const Color4(this.r, this.g, this.b, this.a);

  factory Color4.fromJson(Map<String, dynamic> json) => Color4(
        _num(json, 'r'),
        _num(json, 'g'),
        _num(json, 'b'),
        _num(json, 'a'),
      );

  final double r;
  final double g;
  final double b;
  final double a;

  bool get isBlack => r == 0 && g == 0 && b == 0;
  bool get isOpaque => a == 1;

  Map<String, dynamic> toJson() => <String, dynamic>{'r': r, 'g': g, 'b': b, 'a': a};

  @override
  String toString() => 'Color4($r, $g, $b, $a)';
}

/// 纹理的 tiling / offset（Unity `_MainTex_ST`）。
class TextureTiling {
  const TextureTiling(this.scaleX, this.scaleY, this.offsetX, this.offsetY);

  factory TextureTiling.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> scale =
        (json['scale'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final Map<String, dynamic> offset =
        (json['offset'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    return TextureTiling(
      _num(scale, 'X'),
      _num(scale, 'Y'),
      _num(offset, 'X'),
      _num(offset, 'Y'),
    );
  }

  final double scaleX;
  final double scaleY;
  final double offsetX;
  final double offsetY;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'scale': <String, double>{'X': scaleX, 'Y': scaleY},
        'offset': <String, double>{'X': offsetX, 'Y': offsetY},
      };
}

/// 一个 Unity 材质。
class MaterialDoc {
  const MaterialDoc({
    required this.name,
    required this.kind,
    required this.sourceFile,
    required this.sha1,
    required this.floats,
    required this.colors,
    required this.textures,
    required this.grade,
    required this.gradeReason,
  });

  factory MaterialDoc.fromJson(
    Map<String, dynamic> json, {
    required MaterialGrade grade,
    required String gradeReason,
  }) =>
      MaterialDoc(
        name: _str(json, 'name'),
        kind: _str(json, 'kind'),
        sourceFile: _str(json, 'sourceFile'),
        sha1: _str(json, 'sha1'),
        floats: <String, double>{
          for (final MapEntry<String, dynamic> e
              in ((json['floats'] as Map<String, dynamic>?) ?? const <String, dynamic>{})
                  .entries)
            e.key: (e.value as num).toDouble(),
        },
        colors: <String, Color4>{
          for (final MapEntry<String, dynamic> e
              in ((json['colors'] as Map<String, dynamic>?) ?? const <String, dynamic>{})
                  .entries)
            e.key: Color4.fromJson(e.value as Map<String, dynamic>),
        },
        textures: <String, TextureTiling>{
          for (final MapEntry<String, dynamic> e
              in ((json['textures'] as Map<String, dynamic>?) ?? const <String, dynamic>{})
                  .entries)
            e.key: TextureTiling.fromJson(e.value as Map<String, dynamic>),
        },
        grade: grade,
        gradeReason: gradeReason,
      );

  final String name;

  /// `Glitch` / `Scanline` / `UVMove` / `Glow` / `Ring` / `Flow` / `Dissolve` /
  /// `OneChannel` / `Trail` / `Other`。
  final String kind;
  final String sourceFile;
  final String sha1;

  /// 标量属性，如 `_SrcBlend` / `_RenderingMode`。
  final Map<String, double> floats;
  final Map<String, Color4> colors;
  final Map<String, TextureTiling> textures;
  final MaterialGrade grade;
  final String gradeReason;

  String get gradeLetter => switch (grade) {
        MaterialGrade.a => 'A',
        MaterialGrade.b => 'B',
        MaterialGrade.c => 'C',
      };

  bool get needsWebGlReason => grade == MaterialGrade.c;

  /// 获取所有颜色属性名。
  Set<String> get colorNames => colors.keys.toSet();

  /// 获取所有纹理属性名。
  Set<String> get textureNames => textures.keys.toSet();

  /// 获取所有标量属性名。
  Set<String> get floatNames => floats.keys.toSet();

  /// 获取所有唯一的 kind。
  Set<String> get uniqueKinds => {kind};

  /// 获取所有唯一的 sha1。
  Set<String> get uniqueSha1 => {sha1};
}

/// 扩展：使 MaterialDoc 可迭代。
extension MaterialDocIterable on Iterable<MaterialDoc> {
  /// 按名称查找。
  MaterialDoc? byName(String name) {
    for (final m in this) {
      if (m.name == name) return m;
    }
    return null;
  }

  /// 按 sha1 查找。
  MaterialDoc? bySha1(String sha1) {
    for (final m in this) {
      if (m.sha1 == sha1) return m;
    }
    return null;
  }

  /// 按 kind 查找（返回第一条匹配）。
  MaterialDoc? byKind(String kind) {
    for (final m in this) {
      if (m.kind == kind) return m;
    }
    return null;
  }

  /// 按 grade 过滤。
  Iterable<MaterialDoc> whereGrade(MaterialGrade grade) =>
      where((m) => m.grade == grade);

  /// 获取所有 C 级材质（需要 WebGL 理由）。
  Iterable<MaterialDoc> get cGrade => where((m) => m.needsWebGlReason);

  /// 按 kind 分组。
  Map<String, List<MaterialDoc>> groupByKind() {
    final out = <String, List<MaterialDoc>>{};
    for (final m in this) {
      (out[m.kind] ??= <MaterialDoc>[]).add(m);
    }
    return out;
  }

  /// 按 grade 分组。
  Map<MaterialGrade, List<MaterialDoc>> groupByGrade() {
    final out = <MaterialGrade, List<MaterialDoc>>{};
    for (final m in this) {
      (out[m.grade] ??= <MaterialDoc>[]).add(m);
    }
    return out;
  }

  /// 获取所有唯一的 kind。
  Set<String> get uniqueKinds => {for (final m in this) m.kind};

  /// 获取所有唯一的 sha1。
  Set<String> get uniqueSha1 => {for (final m in this) m.sha1};
}

double _num(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is num) return value.toDouble();
  throw FormatException('材质字段 $key 不是数字：$value');
}

String _str(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is String) return value;
  throw FormatException('材质字段 $key 不是字符串：$value');
}
