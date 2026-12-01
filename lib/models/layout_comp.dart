import 'box_json.dart';

/// 布局组件（`LayoutElement` / `HorizontalLayoutGroup` / `VerticalLayoutGroup` /
/// `ContentSizeFitter` / `GraphicRaycaster` 等）。
///
/// 只有 `component` 与 `fields` 两个稳定字段；具体键随组件类型变化，故意保持
/// `Map`，由布局层按 `component` 分派（手册 §2.5.2 三坑都在使用方处理）。
class LayoutComp {
  const LayoutComp({required this.component, required this.fields});

  factory LayoutComp.fromJson(Map<String, dynamic> json) => LayoutComp(
        component: strAt(json, 'component'),
        fields: mapOrNull(json, 'fields') ?? const <String, dynamic>{},
      );

  final String component;
  final Map<String, dynamic> fields;

  bool get isHorizontalGroup => component == 'HorizontalLayoutGroup';
  bool get isVerticalGroup => component == 'VerticalLayoutGroup';
  bool get isLayoutElement => component == 'LayoutElement';
  bool get isContentSizeFitter => component == 'ContentSizeFitter';

  double? numOf(String key) {
    final Object? value = fields[key];
    return value is num ? value.toDouble() : null;
  }

  int? intOf(String key) {
    final Object? value = fields[key];
    return value is num ? value.toInt() : null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'component': component,
        'fields': fields,
      };
}
