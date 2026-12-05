/// gate_field_usage —— 数据字段必须有消费者，否则它就是「静默死数据」。
///
/// ## 为什么需要这条门禁
///
/// 材质那条线栽过一次：`frame_profile.json` 里有 34 个材质、每个都带完整参数，
/// 分级表还给它们发了 B/C 等级，看起来材质系统在工作。实际上
/// `lib/` 里**没有任何代码读 `materials.json`**，节点 `img.material` 也全空。
/// 数据齐全、文档漂亮、功能为零。
///
/// 同一个形态还有第二处：十态 JSON 从第一天就带 `canvas` 块
/// （`refW/refH/match/scalerMode`），而 `Stage.refW/refH/match` 是三个硬编码
/// 常量，值**恰好相同**，所以 `gate_pixel` 一直 diff=0，谁也看不出问题。
///
/// 这两处都是「数据有、代码不读」。它不产生报错，只产生幻觉。
///
/// 本门禁把这件事机械化：扫十态节点的全部字段路径，逐个在 `lib/` 里找引用，
/// 白名单里的才允许无人读（每条白名单都要写理由）。
///
/// 白名单不是赦免，是**负债登记**：加一条就得写清「为什么这份数据不需要消费者」。
library;

import 'dart:convert';
import 'dart:io';

import 'lib/gate_io.dart';

/// 允许「数据有、代码不读」的字段 → 理由。
///
/// 只收两类：
///   1. **提取侧元数据**：给工具和人看的，渲染不需要（`source`/`hit`…）；
///   2. **Unity 语义上不参与绘制**的字段（`layer` 是相机剔除掩码，不参与排序）。
const Map<String, String> _allowUnused = <String, String>{
  'source': '提取侧包围盒元数据，渲染只用 abs/box',
  'hit': '射线检测标记，Web 端点击走 DOM 层，不用 Unity 的 GraphicRaycaster',
  'layer': 'GameObject.layer 是相机剔除位掩码，不参与 UGUI 绘制序（见 painter 注释）',
  'clip': 'Mask/RectMask2D 的裁剪矩形由 mask 字段表达，clip 是提取侧冗余',
  'canvas.name': 'Canvas 对象名，纯标识',
  'canvas.scaleFactor': '仅在 ConstantPixelSize 模式下生效，本作是 ScaleWithScreenSize',
  'canvas.renderMode': 'ScreenSpaceCamera 在 Web 端等价于固定舞台，无相机对象可绑',
  'rootId': '根节点恒为 parent==null 的那一个，rootId 是提取侧冗余',
  'img.plain': '与 `ImageComp.isPlaceholder` 完全等价（src/sprite/file 全空），'
      '后者从原始字段推导，比冗余标记更可靠；'
      '等价性由 test/image_plain_test.dart 钉住',
  'spine.skeletonDataPathId': 'Spine 加载走 `skeletonDataAsset` 名，'
      'pathId 是提取侧的 PPtr 数值，Web 端没有 pathId 寻址',
};

const List<String> _states = <String>[
  'entrance',
  'catalog',
  'star',
  'mail',
  'reward',
  'talk',
  'wikiDialog',
  'wikiError',
  'bookletCover',
  'bookletPage',
];

void main(List<String> args) {
  final GateCli cli = GateCli.parse(args, name: 'gate_field_usage');
  final Directory root = repoRoot();

  // 收集字段路径。
  //
  // **第一版有 bug**：数组元素保留了容器名，于是节点的字段路径成了
  // `nodes.img.material`（两个点），被 `<= 1` 的深度条件整批过滤掉——
  // 扫描器只看了 `canvas` 和顶层，**从没检查过一个节点字段**。
  // 后来把一个 `img.mysteryField` 注入数据，门禁照样 PASS，才暴露出来。
  // 修法：列表元素是同构的，walk 时把前缀清空，于是节点字段就是
  // `img.material`、`box.w` 这种干净路径。
  final Set<String> fields = <String>{};
  void walk(Object? node, String prefix) {
    if (node is Map) {
      for (final MapEntry<Object?, Object?> e in node.entries) {
        final String key = '${e.key}';
        final String path = prefix.isEmpty ? key : '$prefix.$key';
        if ('.'.allMatches(path).length <= 1) fields.add(path);
        walk(e.value, path);
      }
    } else if (node is List) {
      for (final Object? x in node) {
        walk(x, '');
      }
    }
  }

  for (final String state in _states) {
    final File f = File('${root.path}/app/data/states/$state.json');
    if (!f.existsSync()) continue;
    walk(jsonDecode(f.readAsStringSync()), '');
  }

  // lib 源码全文
  final StringBuffer src = StringBuffer();
  for (final FileSystemEntity e
      in Directory('${root.path}/lib').listSync(recursive: true)) {
    if (e is File && e.path.endsWith('.dart')) {
      src.write(e.readAsStringSync());
    }
  }
  final String code = src.toString();

  final List<String> unused = <String>[];
  for (final String field in fields.toList()..sort()) {
    if (_allowUnused.containsKey(field)) continue;
    final String leaf = field.split('.').last;
    if (code.contains("'$leaf'") ||
        code.contains('"$leaf"') ||
        code.contains('.$leaf')) {
      continue;
    }
    unused.add(field);
  }

  final bool ok = unused.isEmpty;
  cli.report(
    ok: ok,
    metrics: <String, Object?>{
      'fields': fields.length,
      'allowlisted': _allowUnused.length,
      'unused': unused.length,
    },
    detail: ok
        ? '${fields.length} 个数据字段全部有消费者或已登记豁免'
            '（${_allowUnused.length} 条白名单，每条带理由）'
        : '无人读的字段：${unused.take(6).join(', ')}'
            '（要么接上消费者，要么进 _allowUnused 并写清为什么不需要）',
  );
}
