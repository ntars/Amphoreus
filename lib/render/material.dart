/// 材质求值引擎 —— 把 Unity Material 的参数翻译成可绘制的量。
///
/// ## 为什么现在才写
///
/// 34 个材质参数从第一天就在 `app/data/materials.json` 里，但**没有任何代码
/// 读过它**：节点 `img.material` 引用数 0、`lib/` 消费者 0。于是分级表只能
/// 抄手册 §6.8 的 HTML/CSS 时代描述（伪元素、background-position、WebGL），
/// 而那是另一个项目的实现。
///
/// 本文件是第一个真实消费者：它读参数，并按 Unity 的语义算出 UV 变换、
/// 通道选择、混合模式。
///
/// ## 能做什么、不能做什么
///
/// **能**：参数级可追溯的变换。UV 平移、UV 缩放、通道选择、混合模式——
/// 这些在 Unity 里是**数学定义明确**的，同样的参数必然得到同样的结果。
///
/// **不能**：需要 shader 算法的效果（噪声扰动、光晕核、溶解阈值）。
/// 客户端 1641 个 Shader 全是 `Shader #<hash>`，无名称无内容，
/// 拿不到算法就只能近似，不能称 A 级。
///
/// ## 等级判定依据
///
/// `implementedKinds` 是**唯一**的等级许可来源：一个 kind 只有在这里登记，
/// 它的材质才配谈 A/B/C；否则 `gate_materials` 强制标 N。
/// 这防止再次出现「给不存在的实现发等级」。
library;

/// 一个 Unity 材质的参数快照。
///
/// 字段名与 `app/data/materials.json` 一致（`floats` / `colors` / `textures`），
/// 不重命名——重命名会让「参数可追溯」这句话失效。
class MaterialParams {
  MaterialParams({
    required this.name,
    required this.kind,
    required this.floats,
    required this.colors,
    required this.textures,
  });

  final String name;
  final String kind;
  final Map<String, double> floats;

  /// 颜色槽位。Unity 里 Vector 也走颜色槽（如 `_MainSpeed` 是 4 分量），
  /// 所以这里存 4 元组而非 RGBA。
  final Map<String, List<double>> colors;

  /// 贴图槽位：`scale` / `offset`，对应 Unity 的 `m_Scale` / `m_Offset`。
  final Map<String, TexTiling> textures;

  static MaterialParams fromJson(Map<String, Object?> json) {
    final Map<String, double> f = <String, double>{};
    final Object? rawF = json['floats'];
    if (rawF is Map<String, Object?>) {
      rawF.forEach((String k, Object? v) {
        if (v is num) f[k] = v.toDouble();
      });
    }
    final Map<String, List<double>> c = <String, List<double>>{};
    final Object? rawC = json['colors'];
    if (rawC is Map<String, Object?>) {
      rawC.forEach((String k, Object? v) {
        if (v is Map<String, Object?>) {
          c[k] = <double>[
            (v['r'] as num?)?.toDouble() ?? 0,
            (v['g'] as num?)?.toDouble() ?? 0,
            (v['b'] as num?)?.toDouble() ?? 0,
            (v['a'] as num?)?.toDouble() ?? 0,
          ];
        }
      });
    }
    final Map<String, TexTiling> t = <String, TexTiling>{};
    final Object? rawT = json['textures'];
    if (rawT is Map<String, Object?>) {
      rawT.forEach((String k, Object? v) {
        if (v is Map<String, Object?>) {
          final Map<String, Object?>? sc = v['scale'] as Map<String, Object?>?;
          final Map<String, Object?>? of = v['offset'] as Map<String, Object?>?;
          t[k] = TexTiling(
            scaleX: (sc?['X'] as num?)?.toDouble() ?? 1,
            scaleY: (sc?['Y'] as num?)?.toDouble() ?? 1,
            offsetX: (of?['X'] as num?)?.toDouble() ?? 0,
            offsetY: (of?['Y'] as num?)?.toDouble() ?? 0,
          );
        }
      });
    }
    return MaterialParams(
      name: (json['name'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? 'Other',
      floats: f,
      colors: c,
      textures: t,
    );
  }

  /// 取 4 分量向量。缺失时返回全 0——不猜默认值。
  List<double> vec(String slot) => colors[slot] ?? const <double>[0, 0, 0, 0];

  double scalar(String slot, {double fallback = 0}) => floats[slot] ?? fallback;
}

/// 贴图平铺参数，对应 Unity `m_Scale` / `m_Offset`。
class TexTiling {
  const TexTiling({
    required this.scaleX,
    required this.scaleY,
    required this.offsetX,
    required this.offsetY,
  });
  final double scaleX;
  final double scaleY;
  final double offsetX;
  final double offsetY;

  @override
  String toString() =>
      'TexTiling(scale=$scaleX,$scaleY offset=$offsetX,$offsetY)';
}

/// UV 变换结果：把贴图坐标从 `uv` 映射到 `uv * scale + offset`。
class UvTransform {
  const UvTransform(this.scaleX, this.scaleY, this.offsetX, this.offsetY);
  final double scaleX;
  final double scaleY;
  final double offsetX;
  final double offsetY;

  /// 应用到一个 uv 点。
  (double, double) apply(double u, double v) =>
      (u * scaleX + offsetX, v * scaleY + offsetY);

  @override
  String toString() => 'UvTransform(s=$scaleX,$scaleY o=$offsetX,$offsetY)';
}

/// 已实现求值的材质种类。
///
/// **只有登记在这里的 kind 才配谈等级。** 加一个 kind 意味着：
///   · 有对应的 `evaluate*` 函数；
///   · 有数值测试证明它按 Unity 语义算；
///   · 参数确实从 `materials.json` 读，不是写死的。
///
/// 当前登记 3 个，都属于「数学定义明确」的一类。
const Set<String> implementedKinds = <String>{
  'UVMove',
  'Scanline',
  'OneChannel',
};

/// UVMove：主贴图与遮罩贴图各自按速度平移。
///
/// Unity `_Time.y` 是自场景加载以来的秒数。这里用 `tick` 作为时间参数，
/// 由调用方给（`lib/sim` 是纯函数，不碰 `DateTime.now()`）。
///
/// 语义（对齐 Unity 常见写法 `uv + _MainSpeed.xy * _Time.y`）：
///   `uvMain = uv * _MainTex.scale + _MainTex.offset + _MainSpeed.xy * t`
///   `uvMask = uv * _MaskTex.scale  + _MaskTex.offset  + _MaskSpeed.xy * t`
///
/// `_MainSpeed` 的 z/w 分量在 Unity 里常用于第二层或相位，
/// 这里不猜它的含义，只取 x/y——猜错会造出「看似实现」的假象。
class UvMoveSample {
  const UvMoveSample(this.main, this.mask);
  final UvTransform main;
  final UvTransform mask;

  @override
  String toString() => 'UvMoveSample(main=$main, mask=$mask)';
}

UvMoveSample evaluateUvMove(MaterialParams m, double seconds) {
  final List<double> mainSpeed = m.vec('_MainSpeed');
  final List<double> maskSpeed = m.vec('_MaskSpeed');
  final TexTiling main = m.textures['_MainTex'] ??
      const TexTiling(scaleX: 1, scaleY: 1, offsetX: 0, offsetY: 0);
  final TexTiling mask = m.textures['_MaskTex'] ??
      const TexTiling(scaleX: 1, scaleY: 1, offsetX: 0, offsetY: 0);
  return UvMoveSample(
    UvTransform(
      main.scaleX,
      main.scaleY,
      main.offsetX + mainSpeed[0] * seconds,
      main.offsetY + mainSpeed[1] * seconds,
    ),
    UvTransform(
      mask.scaleX,
      mask.scaleY,
      mask.offsetX + maskSpeed[0] * seconds,
      mask.offsetY + maskSpeed[1] * seconds,
    ),
  );
}

/// Scanline：沿 y 滚动的扫描线。
///
/// **第一版写错了**：我编了 `_LineCount` / `_ScanSpeed` 两个参数名，
/// 而这个材质实际只有 `_MainSpeed` / `_MainTex` / `_NoiseSpeed` / `_MaskChannel`。
/// 编参数名 = 造「看似实现」的假象，正是本文件要防的事。
///
/// 真实参数（`UI_TarotBook_Error_1001_Scanline`）：
///   `_MainSpeed = (0, -0.1, 1, 0)` → y 向 −0.1/s 滚动
///   `_MainTex.scale = (1, 2)`      → 竖向平铺 2 次 = **扫描线密度**
///
/// 所以扫描线的「行数」不需要单独参数，它就是贴图的竖向 tiling；
/// 滚动速度就是 `_MainSpeed.y`。语义同 UVMove，只是贴图内容本身是条纹。
class ScanlineSample {
  const ScanlineSample(this.uv, this.tilingY, this.speedY);
  final UvTransform uv;

  /// 竖向平铺次数——贴图里每一格含若干条纹，所以这是「格数」不是「线数」。
  final double tilingY;
  final double speedY;

  /// 走完一格所需秒数。速度 0 时返回 null（不动，无周期）。
  double? get periodSeconds => speedY == 0 ? null : (1 / speedY).abs();

  @override
  String toString() =>
      'ScanlineSample(tilingY=$tilingY speedY=$speedY uv=$uv)';
}

ScanlineSample evaluateScanline(MaterialParams m, double seconds) {
  final List<double> sp = m.vec('_MainSpeed');
  final TexTiling tex = m.textures['_MainTex'] ??
      const TexTiling(scaleX: 1, scaleY: 1, offsetX: 0, offsetY: 0);
  return ScanlineSample(
    UvTransform(
      tex.scaleX,
      tex.scaleY,
      tex.offsetX + sp[0] * seconds,
      tex.offsetY + sp[1] * seconds,
    ),
    tex.scaleY,
    sp[1],
  );
}

/// OneChannel：按 `_MainChannel` 向量从输入色里选通道输出。
///
/// `_MainChannel` 形如 `(0,1,0,1)`——r/g/b/a 四个分量里，1 表示该通道保留。
/// 这是 Unity 里常见的通道重映射写法，语义唯一，可直接实现。
///
/// 返回输出颜色 (r,g,b,a)，每个分量是「输入该通道 × 选中位」。
List<double> evaluateOneChannel(MaterialParams m, List<double> input) {
  final List<double> sel = m.vec('_MainChannel');
  return <double>[
    input[0] * sel[0],
    input[1] * sel[1],
    input[2] * sel[2],
    input[3] * sel[3],
  ];
}

/// 按 kind 分派求值。未实现的 kind 返回 null——调用方据此走「不绘制/降级」，
/// 而不是画一个假的。
Object? evaluate(MaterialParams m, double seconds, {List<double>? inputColor}) {
  switch (m.kind) {
    case 'UVMove':
      return evaluateUvMove(m, seconds);
    case 'Scanline':
      return evaluateScanline(m, seconds);
    case 'OneChannel':
      return evaluateOneChannel(
        m,
        inputColor ?? const <double>[1, 1, 1, 1],
      );
    default:
      return null;
  }
}

/// Unity `Mathf.Repeat`：把值折回 [0, length)。
///
/// 单独暴露是为了让测试能钉住边界行为（负数、恰好等于 length）。
double mathfRepeat(double t, double length) {
  if (length == 0) return 0;
  final double r = t - length * (t / length).floorToDouble();
  return r < 0 ? r + length : r;
}
