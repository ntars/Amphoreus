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

  String? strOf(String key) {
    final Object? value = fields[key];
    return value is String ? value : null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'component': component,
        'fields': fields,
      };

  /// 获取所有字段名。
  Set<String> get fieldNames => fields.keys.toSet();

  /// 获取所有非空字段名。
  Set<String> get nonEmptyFields {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value is String && (entry.value as String).isNotEmpty) {
        result.add(entry.key);
      } else if (entry.value is num && (entry.value as num) != 0) {
        result.add(entry.key);
      } else if (entry.value is bool && (entry.value as bool)) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取字段总数。
  int get fieldCount => fields.length;

  /// 判断是否为空布局组件（所有字段都为默认值）。
  bool get isEmpty => component.isEmpty && fields.isEmpty;

  /// 获取布局类型描述。
  String get layoutTypeDescription {
    if (isHorizontalGroup) return '水平布局组';
    if (isVerticalGroup) return '垂直布局组';
    if (isLayoutElement) return '布局元素';
    if (isContentSizeFitter) return '内容尺寸适配';
    return component;
  }

  /// 获取所有数值字段。
  Map<String, double> get numericFields {
    final result = <String, double>{};
    for (final entry in fields.entries) {
      if (entry.value is num) {
        result[entry.key] = (entry.value as num).toDouble();
      }
    }
    return result;
  }

  /// 获取所有字符串字段。
  Map<String, String> get stringFields {
    final result = <String, String>{};
    for (final entry in fields.entries) {
      if (entry.value is String) {
        result[entry.key] = entry.value as String;
      }
    }
    return result;
  }

  /// 获取所有布尔字段。
  Map<String, bool> get booleanFields {
    final result = <String, bool>{};
    for (final entry in fields.entries) {
      if (entry.value is bool) {
        result[entry.key] = entry.value as bool;
      }
    }
    return result;
  }

  /// 获取所有嵌套对象字段。
  Map<String, Map<String, dynamic>> get objectFields {
    final result = <String, Map<String, dynamic>>{};
    for (final entry in fields.entries) {
      if (entry.value is Map<String, dynamic>) {
        result[entry.key] = entry.value as Map<String, dynamic>;
      }
    }
    return result;
  }

  /// 获取所有数组字段。
  Map<String, List<dynamic>> get arrayFields {
    final result = <String, List<dynamic>>{};
    for (final entry in fields.entries) {
      if (entry.value is List<dynamic>) {
        result[entry.key] = entry.value as List<dynamic>;
      }
    }
    return result;
  }

  /// 获取所有 null 字段。
  Set<String> get nullFields {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value == null && !fields.containsKey(entry.key)) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取字段类型分布统计。
  Map<String, int> get fieldTypes {
    final counts = <String, int>{};
    for (final entry in fields.entries) {
      final type = entry.value.runtimeType.toString();
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  /// 获取布局组件完整描述。
  String get description {
    final parts = <String>[];
    parts.add('type=$layoutTypeDescription');
    if (fields.isNotEmpty) {
      final fieldStrs = <String>[];
      for (final entry in fields.entries) {
        if (entry.value is String && (entry.value as String).isNotEmpty) {
          fieldStrs.add('${entry.key}="${entry.value}"');
        } else if (entry.value is num) {
          fieldStrs.add('${entry.key}=${(entry.value as num).toStringAsFixed(2)}');
        } else if (entry.value is bool) {
          fieldStrs.add('${entry.key}=${entry.value}');
        } else if (entry.value is Map<String, dynamic>) {
          fieldStrs.add('${entry.key}={...}');
        } else if (entry.value is List<dynamic>) {
          fieldStrs.add('${entry.key}=[...]');
        } else if (entry.value != null) {
          fieldStrs.add('${entry.key}=${entry.value}');
        }
      }
      if (fieldStrs.isNotEmpty) {
        parts.add('fields=(${fieldStrs.join(', ')})');
      }
    }
    return 'LayoutComp(${parts.join(', ')})';
  }

  /// 获取水平布局组的间距。
  double? get horizontalSpacing => isHorizontalGroup ? numOf('spacing') : null;

  /// 获取垂直布局组的间距。
  double? get verticalSpacing => isVerticalGroup ? numOf('spacing') : null;

  /// 获取布局元素的强制宽度。
  double? get forcedWidth => isLayoutElement ? numOf('width') : null;

  /// 获取布局元素的强制高度。
  double? get forcedHeight => isLayoutElement ? numOf('height') : null;

  /// 获取内容尺寸适配器的水平模式。
  String? get contentSizeFitterHorizontal => isContentSizeFitter ? strOf('horizontalFit') : null;

  /// 获取内容尺寸适配器的垂直模式。
  String? get contentSizeFitterVertical => isContentSizeFitter ? strOf('verticalFit') : null;

  /// 获取所有字符串字段名。
  Set<String> get stringFieldNames {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value is String && (entry.value as String).isNotEmpty) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取所有数值字段名。
  Set<String> get numericFieldNames {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value is num && (entry.value as num) != 0) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取所有布尔字段名。
  Set<String> get booleanFieldNames {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value is bool && (entry.value as bool)) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取所有嵌套对象字段名。
  Set<String> get objectFieldNames {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value is Map<String, dynamic>) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取所有数组字段名。
  Set<String> get arrayFieldNames {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value is List<dynamic>) {
        result.add(entry.key);
      }
    }
    return result;
  }

  /// 获取所有 null 字段名。
  Set<String> get nullFieldNames {
    final result = <String>{};
    for (final entry in fields.entries) {
      if (entry.value == null && !fields.containsKey(entry.key)) {
        result.add(entry.key);
      }
    }
    return result;
  }
}
