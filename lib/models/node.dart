import 'box.dart';
import 'box_json.dart';
import 'image_comp.dart';
import 'layout_comp.dart';
import 'mask_comp.dart';
import 'spine_comp.dart';
import 'text_comp.dart';

/// 一个 UI 节点（Unity 场景里一个 `RectTransform` + 若干组件）。
///
/// 不可变：所有字段 final，`img`/`text`/`mask`/`spine`/`layout` 为 nullable，
/// `null` 表示该节点没有该组件（不是「未知」）。
///
/// 必填字段清单见 [requiredKeys]：缺任何一个都抛 [FormatException]，对应手册
/// M1 出口「21 个必填字段全部非空」。
class Node {
  const Node({
    required this.id,
    required this.path,
    required this.cls,
    required this.parent,
    required this.depth,
    required this.box,
    required this.abs,
    required this.pivot,
    required this.rot,
    required this.scale,
    required this.active,
    required this.selfActive,
    required this.alpha,
    required this.selfAlpha,
    required this.order,
    required this.layer,
    required this.img,
    required this.text,
    required this.mask,
    required this.spine,
    required this.layout,
    required this.clip,
    required this.hit,
    required this.source,
    this.alphaRest,
    this.dev,
  });

  factory Node.fromJson(Map<String, dynamic> json, {String context = ''}) {
    final List<String> missing = missingKeys(json);
    if (missing.isNotEmpty) {
      throw FormatException(
        '节点缺少必填字段 ${missing.join(',')}${context.isEmpty ? '' : '（$context）'}',
      );
    }
    final Map<String, dynamic>? imgJson = mapOrNull(json, 'img');
    final Map<String, dynamic>? textJson = mapOrNull(json, 'text');
    final Map<String, dynamic>? spineJson = mapOrNull(json, 'spine');
    final Map<String, dynamic>? layoutJson = mapOrNull(json, 'layout');
    final Map<String, dynamic>? sourceJson = mapOrNull(json, 'source');
    if (sourceJson == null) {
      throw FormatException('节点 $context 的 source 不是对象');
    }

    return Node(
      id: strAt(json, 'id', context: context),
      path: strAt(json, 'path', context: context),
      cls: strAt(json, 'cls', context: context),
      parent: strOrNull(json, 'parent'),
      depth: numAt(json, 'depth', context: context).toInt(),
      box: Box.fromJson(mapOrNull(json, 'box') ?? const <String, dynamic>{}),
      abs: Box.fromJson(mapOrNull(json, 'abs') ?? const <String, dynamic>{}),
      pivot: numListAt(json, 'pivot', context: context),
      rot: numAt(json, 'rot', context: context),
      scale: numListAt(json, 'scale', context: context),
      active: boolAt(json, 'active', context: context),
      selfActive: boolAt(json, 'selfActive', context: context),
      alpha: numAt(json, 'alpha', context: context),
      selfAlpha: numAt(json, 'selfAlpha', context: context),
      order: numAt(json, 'order', context: context).toInt(),
      layer: numAt(json, 'layer', context: context).toInt(),
      img: imgJson == null ? null : ImageComp.fromJson(imgJson),
      text: textJson == null ? null : TextComp.fromJson(textJson),
      mask: MaskComp.fromNodeJson(json),
      spine: spineJson == null ? null : SpineComp.fromJson(spineJson),
      layout: layoutJson == null ? null : LayoutComp.fromJson(layoutJson),
      clip: (json['clip'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .toList(growable: false),
      hit: boolAt(json, 'hit', context: context),
      source: sourceJson,
      alphaRest: json['alphaRest'] is num ? (json['alphaRest'] as num).toDouble() : null,
      dev: json['dev'],
    );
  }

  /// 必填键。`parent` 允许值为 null，但键必须存在（根节点也是显式 null）。
  static const List<String> requiredKeys = <String>[
    'id',
    'path',
    'cls',
    'parent',
    'depth',
    'box',
    'abs',
    'pivot',
    'rot',
    'scale',
    'active',
    'selfActive',
    'alpha',
    'selfAlpha',
    'order',
    'layer',
    'img',
    'text',
    'mask',
    'spine',
    'layout',
    'clip',
    'hit',
    'source',
  ];

  /// 缺了哪些必填键（空列表 = 齐全）。测试用它一次报全部缺失，而不是逐个抛。
  static List<String> missingKeys(Map<String, dynamic> json) => <String>[
        for (final String key in requiredKeys)
          if (!json.containsKey(key)) key,
      ];

  final String id;

  /// 逻辑路径（如 `entrance/root/panel`），不是文件系统路径。
  final String path;
  final String cls;
  final String? parent;
  final int depth;

  /// 本地盒（相对父节点，未缩放）。
  final Box box;

  /// 绝对盒（1920×1080 画布坐标，已含全部祖先变换）。
  final Box abs;
  final List<double> pivot;
  final double rot;

  /// `[sx, sy]`。
  final List<double> scale;
  final bool active;
  final bool selfActive;
  final double alpha;
  final double selfAlpha;
  final int order;
  final int layer;
  final ImageComp? img;
  final TextComp? text;
  final MaskComp? mask;
  final SpineComp? spine;
  final LayoutComp? layout;

  /// 该节点上挂的动画 clip 名（十态 dump 目前为空）。
  final List<String> clip;
  final bool hit;

  /// 源几何：`{aabb:{xMin,yMin,xMax,yMax}, local:{l,t,w,h}}`。
  final Map<String, dynamic> source;

  /// 可选：动画播放前的 alpha（带 tween 的节点才有）。
  final double? alphaRest;

  /// 可选：调试附注。
  final Object? dev;

  bool get isRoot => parent == null;

  /// 叶子判定需要全表，放在图层里做。
  bool get isLeaf => false;

  double get area => abs.w * abs.h;
  bool get hasVisual => img != null || text != null || spine != null;

  /// 节点是否可见：有视觉组件、active && selfActive、alpha > 0.004。
  bool get isVisible => hasVisual && active && selfActive && alpha > 0.004;

  /// 获取所有子节点（通过 parent ID 匹配）。
  static List<Node> childrenOf(List<Node> all, String parentId) => <Node>[
        for (final Node n in all)
          if (n.parent == parentId) n,
      ];

  /// 获取所有后代节点（递归）。
  static List<Node> descendantsOf(List<Node> all, String parentId) {
    final List<Node> result = <Node>[];
    final List<String> queue = <String>[parentId];
    while (queue.isNotEmpty) {
      final String currentId = queue.removeAt(0);
      for (final Node n in childrenOf(all, currentId)) {
        result.add(n);
        queue.add(n.id);
      }
    }
    return result;
  }

  /// 源 AABB（`source.aabb`）；缺失返回 [Box.zero]。
  Box get sourceAabb {
    final Object? aabb = source['aabb'];
    if (aabb is! Map<String, dynamic>) return Box.zero;
    final double xMin = (aabb['xMin'] as num?)?.toDouble() ?? 0;
    final double yMin = (aabb['yMin'] as num?)?.toDouble() ?? 0;
    final double xMax = (aabb['xMax'] as num?)?.toDouble() ?? 0;
    final double yMax = (aabb['yMax'] as num?)?.toDouble() ?? 0;
    return Box(xMin, yMin, xMax - xMin, yMax - yMin);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'path': path,
        'cls': cls,
        'parent': parent,
        'depth': depth,
        'box': box.toJson(),
        'abs': abs.toJson(),
        'pivot': pivot,
        'rot': rot,
        'scale': scale,
        'active': active,
        'selfActive': selfActive,
        'alpha': alpha,
        'selfAlpha': selfAlpha,
        'order': order,
        'layer': layer,
        'img': img?.toJson(),
        'text': text?.toJson(),
        'mask': mask?.kind,
        'maskKind': mask?.kind,
        'maskType': mask?.type,
        'reverseMask': mask?.reverse ?? false,
        'smoothMaskReverse': mask?.smoothReverse ?? false,
        'smoothMask': mask?.smooth,
        'maskRadius': mask?.radius ?? 0,
        'maskSprite': mask?.sprite,
        'maskShow': mask?.show ?? true,
        'spine': spine?.toJson(),
        'layout': layout?.toJson(),
        'clip': clip,
        'hit': hit,
        'source': source,
        if (alphaRest != null) 'alphaRest': alphaRest,
        if (dev != null) 'dev': dev,
      };

  @override
  String toString() => 'Node($id, $path, abs=$abs)';
}
