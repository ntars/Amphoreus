/// 动画数据模型（手册 T-M1-04）。
///
/// 与 `app/data/anim/clips/*.json` 一一对应：一个 clip 是若干条 `Curve`，
/// 每条曲线按 Unity 的 `path` + `attribute` 定位到节点属性。
///
/// 纯 Dart，不依赖 Flutter：`tool/` 下的脚本要能在 `dart run` 里直接用它。
library;

/// 一个关键帧。`t` 秒，`v` 值（dump 里只有标量）。
class Keyframe {
  const Keyframe(this.t, this.v);

  factory Keyframe.fromJson(Map<String, dynamic> json) => Keyframe(
        _num(json, 't'),
        _num(json, 'v'),
      );

  final double t;
  final double v;

  Map<String, dynamic> toJson() => <String, dynamic>{'t': t, 'v': v};

  @override
  String toString() => 'Keyframe($t, $v)';
}

/// 一条属性曲线。`classId` 是 Unity 组件类型号（1=GameObject, 114=MonoBehaviour…）。
class Curve {
  const Curve({
    required this.attribute,
    required this.path,
    required this.classId,
    required this.keyframes,
  });

  factory Curve.fromJson(Map<String, dynamic> json) => Curve(
        attribute: _str(json, 'attribute'),
        path: _str(json, 'path'),
        classId: _num(json, 'classId').toInt(),
        keyframes: <Keyframe>[
          for (final dynamic raw in (json['keyframes'] as List<dynamic>? ?? const <dynamic>[]))
            Keyframe.fromJson(raw as Map<String, dynamic>),
        ],
      );

  /// Unity 属性名，如 `m_Alpha` / `m_Color.a` / `m_AnchoredPosition.x`。
  final String attribute;

  /// Unity 层级路径哈希，如 `path_1499414294`；对应 dump 的 `dev` 字段。
  final String path;
  final int classId;
  final List<Keyframe> keyframes;

  double get firstT => keyframes.isEmpty ? 0 : keyframes.first.t;
  double get lastT => keyframes.isEmpty ? 0 : keyframes.last.t;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'attribute': attribute,
        'path': path,
        'classId': classId,
        'keyframes': <Map<String, dynamic>>[for (final Keyframe k in keyframes) k.toJson()],
      };
}

/// 一个动画 clip。
class Clip {
  const Clip({
    required this.name,
    required this.source,
    required this.duration,
    required this.sampleRate,
    required this.loop,
    required this.curves,
  });

  factory Clip.fromJson(Map<String, dynamic> json) => Clip(
        name: _str(json, 'name'),
        source: _str(json, 'source'),
        duration: _num(json, 'duration'),
        sampleRate: _num(json, 'sampleRate'),
        loop: json['loop'] == true,
        curves: <Curve>[
          for (final dynamic raw in (json['curves'] as List<dynamic>? ?? const <dynamic>[]))
            Curve.fromJson(raw as Map<String, dynamic>),
        ],
      );

  final String name;

  /// 源文件名，如 `Disabled.anim`。
  final String source;
  final double duration;
  final double sampleRate;
  final bool loop;
  final List<Curve> curves;

  int get keyframeCount =>
      curves.fold<int>(0, (int sum, Curve c) => sum + c.keyframes.length);

  /// 按 `path` + `attribute` 找曲线；没绑到返回 null（M5 的 124 条未绑定曲线就是它）。
  Curve? curveOf(String path, String attribute) {
    for (final Curve curve in curves) {
      if (curve.path == path && curve.attribute == attribute) return curve;
    }
    return null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'source': source,
        'duration': duration,
        'sampleRate': sampleRate,
        'loop': loop,
        'curves': <Map<String, dynamic>>[for (final Curve c in curves) c.toJson()],
      };
}

double _num(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is num) return value.toDouble();
  throw FormatException('clip 字段 $key 不是数字：$value');
}

String _str(Map<String, dynamic> json, String key) {
  final Object? value = json[key];
  if (value is String) return value;
  throw FormatException('clip 字段 $key 不是字符串：$value');
}
