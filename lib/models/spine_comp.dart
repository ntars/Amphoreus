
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
}
