/// dump JSON 的宽松读取工具。
///
/// 严格点只有一个：**必填键必须存在**（手册 M1 出口：21 个必填字段全部非空），
/// 缺失直接抛 [FormatException]，不许静默给默认值——那会让「缺数据」看起来像
/// 「数据是 0」。
library;

/// 读必填数字。
double numAt(Map<String, dynamic> json, String key, {String context = ''}) {
  if (!json.containsKey(key)) {
    throw FormatException('缺少必填字段 $key${context.isEmpty ? '' : '（$context）'}');
  }
  final Object? value = json[key];
  if (value is num) return value.toDouble();
  if (value is String) {
    final double? parsed = double.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('字段 $key 不是数字：$value${context.isEmpty ? '' : '（$context）'}');
}

/// 读必填字符串（允许空串，但不允许键缺失或类型不符）。
String strAt(Map<String, dynamic> json, String key, {String context = ''}) {
  if (!json.containsKey(key)) {
    throw FormatException('缺少必填字段 $key${context.isEmpty ? '' : '（$context）'}');
  }
  final Object? value = json[key];
  if (value is String) return value;
  throw FormatException('字段 $key 不是字符串：$value${context.isEmpty ? '' : '（$context）'}');
}

/// 读可空字符串。
String? strOrNull(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  return value is String && value.isNotEmpty ? value : null;
}

/// 读必填布尔。
bool boolAt(Map<String, dynamic> json, String key, {String context = ''}) {
  if (!json.containsKey(key)) {
    throw FormatException('缺少必填字段 $key${context.isEmpty ? '' : '（$context）'}');
  }
  final Object? value = json[key];
  if (value is bool) return value;
  throw FormatException('字段 $key 不是布尔：$value${context.isEmpty ? '' : '（$context）'}');
}

/// 读必填数组，元素为数字。
List<double> numListAt(Map<String, dynamic> json, String key, {String context = ''}) {
  if (!json.containsKey(key)) {
    throw FormatException('缺少必填字段 $key${context.isEmpty ? '' : '（$context）'}');
  }
  final Object? value = json[key];
  if (value is! List<dynamic>) {
    throw FormatException('字段 $key 不是数组：$value${context.isEmpty ? '' : '（$context）'}');
  }
  return value.map<double>((dynamic item) {
    if (item is num) return item.toDouble();
    throw FormatException('字段 $key 含非数字元素：$item');
  }).toList(growable: false);
}

/// 读可空对象。
Map<String, dynamic>? mapOrNull(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is Map<String, dynamic>) return value;
  if (value is Map<dynamic, dynamic>) return value.cast<String, dynamic>();
  return null;
}

/// 浅比较两个 JSON 值（测试与规范化用）。
bool deepEquals(Object? a, Object? b) {
  if (a is Map<String, dynamic> && b is Map<String, dynamic>) {
    if (a.length != b.length) return false;
    for (final String key in a.keys) {
      if (!b.containsKey(key) || !deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List<dynamic> && b is List<dynamic>) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// 宽松读取：组件字段在 Unity 里未赋值时序列化为 null，属正常状态。
String strOrEmpty(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  return value is String ? value : '';
}

double numOr(Map<String, dynamic> json, String key, double fallback) {
  final Object? value = json[key];
  return value is num ? value.toDouble() : fallback;
}

bool boolOrFalse(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  return value is bool ? value : false;
}

List<double> numListOrEmpty(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is! List<dynamic>) return const <double>[];
  return <double>[
    for (final dynamic item in value)
      if (item is num) item.toDouble(),
  ];
}

/// 读可空字符串列表。
List<String>? strListOrNull(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is! List<dynamic>) return null;
  return <String>[
    for (final dynamic item in value)
      if (item is String && item.isNotEmpty) item,
  ];
}

/// 读嵌套对象，缺失时返回默认值。
Map<String, dynamic> mapOrDefault(
  Map<String, dynamic> json,
  String key, {
  Map<String, dynamic>? fallback,
}) {
  final Object? value = json[key];
  if (value is Map<String, dynamic>) return value;
  if (value is Map<dynamic, dynamic>) return value.cast<String, dynamic>();
  return fallback ?? const <String, dynamic>{};
}

/// 读嵌套对象列表，缺失时返回空列表。
List<Map<String, dynamic>> mapListOrDefault(
  Map<String, dynamic> json,
  String key, {
  List<Map<String, dynamic>>? fallback,
}) {
  final Object? value = json[key];
  if (value is! List<dynamic>) return fallback ?? const <Map<String, dynamic>>[];
  return <Map<String, dynamic>>[
    for (final dynamic item in value)
      if (item is Map<String, dynamic>) item,
  ];
}
