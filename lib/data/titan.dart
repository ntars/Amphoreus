/// T-M1-08：`assets/data/titans.json` 的只读模型（九泰坦贴图名与配色）。
///
/// 数据由 `tool/export_titans.py` 生成，来源三处：
/// - `hsr_all_assets.sqlite3` 的 `tarotbooktitanicon` Texture2D 记录（贴图名/容器/block/pathId）
/// - `attic/legacy-2026-11/out/il2cpp/dump.cs` 的 `RogueTitanType` 枚举
/// - `attic/legacy-2026-11/dump/bookletCover.json` 的 `Image.color`（只有 01_Ianos 能命中）
///
/// `colorResolved == false` 的条目表示配色**未解出**，不是没写：
/// 九张贴图本身是白色单色蒙版，配色只在 UI Image 的 `m_Color`，
/// 而目标 CAB 无 typetree（`enable_type_tree=0`）读不出 MonoBehaviour。
library;

/// 一条泰坦配色，`rgba` 为 0..1 的分量。
class TitanColor {
  const TitanColor({
    required this.hex,
    required this.rgba,
    required this.source,
    required this.node,
  });

  final String hex;
  final List<double> rgba;
  final String source;
  final String? node;

  static TitanColor fromJson(Map<String, Object?> json) {
    final rgba = (json['rgba'] as List<Object?>).cast<num>().map((n) => n.toDouble()).toList();
    if (rgba.length != 4) {
      throw FormatException('泰坦配色 rgba 必须 4 个分量：$rgba');
    }
    return TitanColor(
      hex: json['hex'] as String,
      rgba: List<double>.unmodifiable(rgba),
      source: json['source'] as String,
      node: json['node'] as String?,
    );
  }
}

/// 一个泰坦条目。
class Titan {
  const Titan({
    required this.no,
    required this.id,
    required this.sprite,
    required this.texture,
    required this.container,
    required this.block,
    required this.pathId,
    required this.hash,
    required this.offset,
    required this.rogueTitanType,
    required this.colorResolved,
    required this.color,
  });

  /// 两位编号，`01`…`09`。
  final String no;

  /// 泰坦英文名，`Ianos`…`Moneta`。
  final String id;

  /// Sprite 名，形如 `01_Ianos`。
  final String sprite;

  /// Texture2D 名，形如 `01_ianos`。
  final String texture;

  final String container;
  final String block;
  final int pathId;
  final String hash;
  final int offset;

  /// `RPG.GameCore.RogueTitanType` 枚举值；`Georia` 不在枚举里，为 null。
  final int? rogueTitanType;

  /// 配色是否解出。false 时 [color] 必为 null。
  final bool colorResolved;

  final TitanColor? color;

  static Titan fromJson(Map<String, Object?> json) {
    final color = json['color'];
    final resolved = json['colorResolved'] as bool;
    if (resolved != (color != null)) {
      throw FormatException('${json['sprite']} 的 colorResolved 与 color 不一致');
    }
    return Titan(
      no: json['no'] as String,
      id: json['id'] as String,
      sprite: json['sprite'] as String,
      texture: json['texture'] as String,
      container: json['container'] as String,
      block: json['block'] as String,
      pathId: json['pathId'] as int,
      hash: json['hash'] as String,
      offset: json['offset'] as int,
      rogueTitanType: json['rogueTitanType'] as int?,
      colorResolved: resolved,
      color: color == null
          ? null
          : TitanColor.fromJson((color as Map).cast<String, Object?>()),
    );
  }
}

/// 整个 `titans.json`。
class TitanTable {
  TitanTable({
    required this.schema,
    required this.generatedFrom,
    required this.total,
    required this.colorResolved,
    required this.colorBlocker,
    required this.titans,
  });

  final int schema;
  final List<String> generatedFrom;
  final int total;

  /// 文档声明的已解出配色条数，必须等于实际计数。
  final int colorResolved;

  /// 配色未解出的原因说明（书面记录，不是占位符）。
  final String colorBlocker;

  final List<Titan> titans;

  factory TitanTable.fromJson(Map<String, Object?> json) {
    final raw = (json['titans'] as List<Object?>);
    final titans = <Titan>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) {
        throw FormatException('titans[$i] 不是对象');
      }
      titans.add(Titan.fromJson(item.cast<String, Object?>()));
    }
    return TitanTable(
      schema: json['schema'] as int,
      generatedFrom: (json['generatedFrom'] as List<Object?>).cast<String>(),
      total: json['total'] as int,
      colorResolved: json['colorResolved'] as int,
      colorBlocker: json['colorBlocker'] as String,
      titans: titans,
    );
  }

  Titan? byId(String id) {
    for (final t in titans) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// 按两位编号查找（如 '01' → Ianos）。
  Titan? byNo(String no) {
    for (final t in titans) {
      if (t.no == no) return t;
    }
    return null;
  }

  /// 按编号排序（字符串比较，'01' < '02' < ... < '09'）。
  List<Titan> get sortedByNo => List<Titan>.from(titans)..sort((a, b) => a.no.compareTo(b.no));

  /// 按名称排序。
  List<Titan> get sortedById => List<Titan>.from(titans)..sort((a, b) => a.id.compareTo(b.id));

  Iterable<Titan> get withColor => titans.where((t) => t.colorResolved);

  /// 供 M6 材质层引用的 hex 表：只含已解出的条目。
  Map<String, String> get hexByTitan => {
        for (final t in withColor) t.id: t.color!.hex,
      };

  @override
  String toString() =>
      'TitanTable(total: $total, colorResolved: $colorResolved)';
}