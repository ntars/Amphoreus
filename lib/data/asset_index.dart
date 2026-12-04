/// T-M1-07：`assets/data/asset_index.json` 的只读模型。
///
/// 索引由 `tool/export_asset_index.py` 从 `hsr_all_assets.sqlite3` 的
/// tarotbook 子集（10,407 条）导出，只作离线查表用，不回写 sqlite。
///
/// 纯 Dart：不许 import `dart:ui` / `package:flutter/*`，
/// 否则 `dart run tool/*.dart` 无法加载（与 lib/models 同一约束）。
library;

/// 一条资产记录，对应 sqlite `assets` 表的一行。
class AssetEntry {
  const AssetEntry({
    required this.id,
    required this.name,
    required this.container,
    required this.type,
    required this.block,
    required this.pathId,
    required this.hash,
    required this.offset,
  });

  /// sqlite 主键。
  final int id;

  /// Asset 名（Unity 的 `m_Name`）。
  final String name;

  /// 容器路径，形如 `assets/asbres/ui/tarotbook/widget/xxx.prefab`。
  final String container;

  /// Unity 类型名：MonoBehaviour / Sprite / Texture2D / AnimationClip / Material /
  /// Animator / Mesh / Shader。
  final String type;

  /// 来源 bundle，形如 `16779d3492d72f6bb739bfbd95c437dd.block`。
  final String block;

  /// Unity PathID，有符号 64 位（实测跨满 i64 区间）。
  final int pathId;

  /// 资源 hash（13~16 位十六进制串）。
  final String hash;

  /// 在 bundle 内的字节偏移。
  final int offset;

  bool get isPrefab => container.endsWith('.prefab');

  /// 扩展名（不含点）。
  String get ext {
    final dot = container.lastIndexOf('.');
    final slash = container.lastIndexOf('/');
    return dot > slash && dot >= 0 ? container.substring(dot + 1) : '';
  }

  /// 容器所在目录（去掉文件名），无目录时返回空串。
  String get dir {
    final slash = container.lastIndexOf('/');
    return slash < 0 ? '' : container.substring(0, slash);
  }

  /// 容器文件名（含扩展名）。
  String get fileName {
    final slash = container.lastIndexOf('/');
    return slash < 0 ? container : container.substring(slash + 1);
  }

  static AssetEntry fromJson(Map<String, Object?> json, {String context = ''}) {
    final where = context.isEmpty ? '' : ' ($context)';
    int intAt(String key) {
      final v = json[key];
      if (v is int) return v;
      throw FormatException('资产记录缺少整型字段 $key$where');
    }

    String strAt(String key) {
      final v = json[key];
      if (v is String && v.isNotEmpty) return v;
      throw FormatException('资产记录缺少字符串字段 $key$where');
    }

    return AssetEntry(
      id: intAt('id'),
      name: strAt('name'),
      container: strAt('container'),
      type: strAt('type'),
      block: strAt('block'),
      pathId: intAt('pathId'),
      hash: strAt('hash'),
      offset: intAt('offset'),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'container': container,
        'type': type,
        'block': block,
        'pathId': pathId,
        'hash': hash,
        'offset': offset,
      };

  @override
  String toString() => 'AssetEntry($type $container)';

  @override
  bool operator ==(Object other) =>
      other is AssetEntry &&
      other.id == id &&
      other.name == name &&
      other.container == container &&
      other.type == type &&
      other.block == block &&
      other.pathId == pathId &&
      other.hash == hash &&
      other.offset == offset;

  @override
  int get hashCode =>
      Object.hash(id, name, container, type, block, pathId, hash, offset);
}

/// 整个索引文档。
class AssetIndex {
  AssetIndex({
    required this.schema,
    required this.generatedFrom,
    required this.where,
    required this.total,
    required this.byType,
    required this.assets,
  });

  final int schema;
  final String generatedFrom;

  /// 导出时的 SQL WHERE，用于对账口径。
  final String where;

  /// 文档声明的条数，必须等于 `assets.length`。
  final int total;

  /// 类型 -> 条数。
  final Map<String, int> byType;

  final List<AssetEntry> assets;

  factory AssetIndex.fromJson(Map<String, Object?> json, {String context = ''}) {
    final where = context.isEmpty ? '' : ' ($context)';
    T typed<T>(String key) {
      final v = json[key];
      if (v is T) return v;
      throw FormatException('资产索引缺少字段 $key$where');
    }

    final rawAssets = typed<List<Object?>>('assets');
    final assets = <AssetEntry>[];
    for (var i = 0; i < rawAssets.length; i++) {
      final item = rawAssets[i];
      if (item is! Map) {
        throw FormatException('资产索引 assets[$i] 不是对象$where');
      }
      assets.add(
        AssetEntry.fromJson(
          item.cast<String, Object?>(),
          context: 'assets[$i]',
        ),
      );
    }

    final rawByType = typed<Map<Object?, Object?>>('byType');
    final byType = <String, int>{};
    rawByType.forEach((k, v) {
      if (k is! String || v is! int) {
        throw FormatException('资产索引 byType 含非法条目 $k$where');
      }
      byType[k] = v;
    });

    return AssetIndex(
      schema: typed<int>('schema'),
      generatedFrom: typed<String>('generatedFrom'),
      where: typed<String>('where'),
      total: typed<int>('total'),
      byType: byType,
      assets: assets,
    );
  }

  /// 某类型的全部记录。
  List<AssetEntry> ofType(String type) =>
      assets.where((a) => a.type == type).toList(growable: false);

  /// 某容器的第一条记录（同容器可能挂多个类型）。
  AssetEntry? byContainer(String container) {
    for (final a in assets) {
      if (a.container == container) return a;
    }
    return null;
  }

  /// 按名称查找（返回第一条匹配）。
  AssetEntry? byName(String name) {
    for (final a in assets) {
      if (a.name == name) return a;
    }
    return null;
  }

  /// 按 hash 查找（返回第一条匹配）。
  AssetEntry? byHash(String hash) {
    for (final a in assets) {
      if (a.hash == hash) return a;
    }
    return null;
  }

  /// 按 pathId 查找（返回第一条匹配）。
  AssetEntry? byPathId(int pathId) {
    for (final a in assets) {
      if (a.pathId == pathId) return a;
    }
    return null;
  }

  /// 容器 -> 记录列表，保留文档顺序。
  Map<String, List<AssetEntry>> groupByContainer() {
    final out = <String, List<AssetEntry>>{};
    for (final a in assets) {
      (out[a.container] ??= <AssetEntry>[]).add(a);
    }
    return out;
  }

  Iterable<AssetEntry> get prefabs => assets.where((a) => a.isPrefab);

  Set<String> get prefabContainers =>
      prefabs.map((a) => a.container).toSet();

  Set<String> get blocks => assets.map((a) => a.block).toSet();

  @override
  String toString() =>
      'AssetIndex(total: $total, byType: ${byType.length}, assets: ${assets.length})';
}
