
/// Spine 组件（`SkeletonGraphic`）。
///
/// 十态 dump 里 `spine` 目前全为 `null`（入口页与十个 P0 状态确实没有 Spine 骨骼
/// 绘制），因此这里**保留原始 Map 并只暴露通用键**：字段集随 dump 版本变化，
/// 硬编码字段名会在补导出后失真（手册 R-AMP-07：数据不足写 BLOCKED，不编造）。
class SpineComp {
  const SpineComp(this.raw);

  factory SpineComp.fromJson(Map<String, dynamic> json) => SpineComp(json);

  /// 原始 dump 字段，未做任何改写。
  final Map<String, dynamic> raw;

  String get skin => raw['skin'] is String ? raw['skin'] as String : '';
  String get animation => raw['animation'] is String ? raw['animation'] as String : '';
  String get atlas => raw['atlas'] is String ? raw['atlas'] as String : '';
  String get skeleton => raw['skeleton'] is String ? raw['skeleton'] as String : '';
  bool get flipX => raw['flipX'] == true;
  bool get flipY => raw['flipY'] == true;
  double get timeScale =>
      raw['timeScale'] is num ? (raw['timeScale'] as num).toDouble() : 1;

  /// 有骨骼名才算能渲染；空 Map 视为无效 Spine（渲染层必须报错，不许跳过）。
  bool get isRenderable => skin.isNotEmpty || skeleton.isNotEmpty || atlas.isNotEmpty;

  Map<String, dynamic> toJson() => Map<String, dynamic>.of(raw);

  /// 与 [numAt] 同义的便捷读法，供渲染层取自定义字段。
  double? numOf(String key) {
    final Object? value = raw[key];
    return value is num ? value.toDouble() : null;
  }

  /// 获取所有原始字段名（去重）。
  Set<String> get fieldNames => raw.keys.toSet();

  /// 获取所有原始字段值（按名称）。
  Map<String, Object?> get allFields => Map<String, Object?>.of(raw);

  /// 判断是否有自定义字段（非标准字段）。
  bool get hasCustomFields => raw.keys.toSet().difference({
        'skin', 'animation', 'atlas', 'skeleton', 'flipX', 'flipY',
        'timeScale', 'rpa', 'skeletonDataAsset', 'previewScale',
      }).isNotEmpty;

  /// 获取自定义字段名。
  Set<String> get customFieldNames => raw.keys.toSet().difference({
        'skin', 'animation', 'atlas', 'skeleton', 'flipX', 'flipY',
        'timeScale', 'rpa', 'skeletonDataAsset', 'previewScale',
      });

  /// 获取所有字符串字段。
  Map<String, String> get stringFields => {
        for (final entry in raw.entries)
          if (entry.value is String) entry.key: entry.value as String,
      };

  /// 获取所有数值字段。
  Map<String, double> get numericFields => {
        for (final entry in raw.entries)
          if (entry.value is num) entry.key: (entry.value as num).toDouble(),
      };

  /// 获取所有布尔字段。
  Map<String, bool> get booleanFields => {
        for (final entry in raw.entries)
          if (entry.value is bool) entry.key: entry.value as bool,
      };

  /// 获取所有嵌套对象字段。
  Map<String, Map<String, dynamic>> get objectFields => {
        for (final entry in raw.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: entry.value as Map<String, dynamic>,
      };

  /// 获取所有数组字段。
  Map<String, List<dynamic>> get arrayFields => {
        for (final entry in raw.entries)
          if (entry.value is List<dynamic>) entry.key: entry.value as List<dynamic>,
      };

  /// 获取所有 null 字段。
  Set<String> get nullFields => {
        for (final entry in raw.entries)
          if (entry.value == null && !raw.containsKey(entry.key)) entry.key,
      };

  /// 获取字段类型分布统计。
  Map<String, int> get fieldTypes {
    final counts = <String, int>{};
    for (final entry in raw.entries) {
      final type = entry.value.runtimeType.toString();
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  /// 判断是否为空 Spine（所有标准字段都为空）。
  bool get isEmpty => skin.isEmpty && animation.isEmpty && atlas.isEmpty && skeleton.isEmpty;

  /// 获取所有非空字段名。
  Set<String> get nonEmptyFields => {
        for (final entry in raw.entries)
          if (entry.value is String && (entry.value as String).isNotEmpty) entry.key,
        for (final entry in raw.entries)
          if (entry.value is num && (entry.value as num) != 0) entry.key,
        for (final entry in raw.entries)
          if (entry.value is bool && (entry.value as bool)) entry.key,
      };

  /// 获取所有非 null 字段名。
  Set<String> get nonNullFields => {
        for (final entry in raw.entries)
          if (entry.value != null) entry.key,
      };

  /// 获取字段总数。
  int get fieldCount => raw.length;

  /// 判断是否有动画（animation 非空）。
  bool get hasAnimation => animation.isNotEmpty;

  /// 判断是否有皮肤（skin 非空）。
  bool hasSkin(String skinName) => skin == skinName;

  /// 判断是否有 atlas。
  bool hasAtlas(String atlasName) => atlas == atlasName;

  /// 判断是否有 skeleton。
  bool hasSkeleton(String skeletonName) => skeleton == skeletonName;

  /// 获取所有动画名（从 animation 字段）。
  List<String> get animations => [animation].where((a) => a.isNotEmpty).toList();

  /// 获取所有皮肤名（从 skin 字段）。
  List<String> get skins => [skin].where((s) => s.isNotEmpty).toList();

  /// 获取所有 atlas 名（从 atlas 字段）。
  List<String> get atlases => [atlas].where((a) => a.isNotEmpty).toList();

  /// 获取所有 skeleton 名（从 skeleton 字段）。
  List<String> get skeletons => [skeleton].where((s) => s.isNotEmpty).toList();
}
