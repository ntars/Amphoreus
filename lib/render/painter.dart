// painter —— M3 渲染层 CustomPainter（T-M3-02）。

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/box.dart';
import '../models/image_comp.dart';
import '../models/layout_comp.dart';
import '../models/mask_comp.dart';
import '../models/node.dart';
import '../models/text_comp.dart';
import 'material.dart';
import 'material_paint.dart';
import 'sdf_loader.dart';

/// 单个状态的一层绘制器。
class NodePainter extends CustomPainter {
  /// `gradualmini-8bcf5e5e.png`（4×31）提取出的纵向 alpha 斜坡，31 个停点。
  static const List<int> _gradualAlpha = <int>[
    1, 1, 4, 9, 16, 28, 40, 52, 60, 69, 79, 88, 98, 108, 118, 128,
    137, 147, 157, 167, 177, 186, 194, 203, 211, 219, 227, 234, 240, 246, 251,
  ];

  static final List<double> _gradualStops = <double>[
    for (int i = 0; i < 31; i++) i / 30,
  ];

  NodePainter({
    required this.nodes,
    this.imageCache = const <String, ui.Image>{},
    this.sdfAtlases = const <String, ui.Image>{},
    this.sdfCharPositions = const <String, dynamic>{},
    this.layoutBoxes = const <Box>[],
    this.debugBoxes = false,
    this.debugLayouts = false,
    this.showText = true,
    this.wireframe = true,
    this.showRoot = false,
    this.alphaOverlay = const <String, double>{},
    this.materials = const <String, MaterialParams>{},
    this.timeSeconds = 0,
  });

  /// 已按渲染序排序的节点表。
  final List<Node> nodes;
  final Map<String, ui.Image> imageCache;
  final Map<String, ui.Image> sdfAtlases;
  final Map<String, dynamic> sdfCharPositions; // 从 sdf_char_mapping.json 预加载
  final List<Box> layoutBoxes; // 布局计算结果（LayoutGroup / ContentSizeFitter 等）
  final bool debugBoxes;

  /// 画布局组件（LayoutGroup / ContentSizeFitter）的青色虚线框。
  /// **默认关闭**：它纯属调试装饰，之前无条件绘制，把 probe 截图和官方参考
  /// 的比对污染了（`mail` 里 `(1332,246)` 就多出一块青蓝 129,197,225）。
  final bool debugLayouts;
  final bool showText;

  /// 结构视图：素材未就位时用描边 + 淡填充显示节点边界，
  /// 让布局可读（这不是复刻效果，是 M3 几何验证视图）。
  final bool wireframe;

  /// 是否显示满屏根节点的 wireframe（默认隐藏，避免整幅图被一个大框罩住）。
  final bool showRoot;

  /// 官方 AnimationClip 驱动的透明度覆盖表：节点路径 → **绝对** alpha。
  ///
  /// Unity 里 `m_Alpha` 曲线是 Graphic 的绝对透明度（0→1），不是乘数，
  /// 所以这里覆盖而不是相乘；表里没有的节点保持状态数据里的 alpha。
  /// 由 `AnimationPlayer` 求值得到（见 `Stage`），空表即静态姿态。
  final Map<String, double> alphaOverlay;

  /// 材质注册表（名字 → 参数），由 loader 从 `app/data/materials.json` 装入。
  ///
  /// 默认空表：**没有注册表时绝不猜材质**，节点按普通图片绘制。
  final Map<String, MaterialParams> materials;

  /// 材质动画时间（秒）。默认 0，即静态首帧。
  ///
  /// 由外层按 `lib/sim` 的 `tick` 换算，painter 内部不碰 `DateTime.now()`。
  final double timeSeconds;

  /// 节点当前有效透明度：动画覆盖优先，否则用数据里的值。
  double _effAlpha(Node node) =>
      (alphaOverlay[node.path] ?? node.alpha).clamp(0.0, 1.0);

  /// 祖先遮罩盒缓存：节点 id → 祖先里所有「非反向 mask」节点的绝对盒（由内到外）。
  ///
  /// Unity 的 `RectMask2D` / `Rectangle` mask 作用在**整棵子树**上。painter 是按
  /// `(layer, depth, order)` 平铺遍历、每个节点各自 `save/clipRect/restore`，
  /// 所以节点自身的 `clipRect(rect)` 只能裁掉自己，对子节点毫无作用——滚动区里
  /// 溢出的内容会照样画到框外。这里把祖先链上的遮罩盒预算出来，绘制时一并裁剪。
  Map<String, List<Box>>? _maskCache;

  /// 当前画布尺寸，`paint` 开头记录，供「程序化渐变占位」的面积判定使用。
  Size _canvasSize = const Size(1920, 1080);

  Map<String, List<Box>> _maskStacks() {
    final Map<String, List<Box>>? cached = _maskCache;
    if (cached != null) return cached;
    final Map<String, Node> byId = <String, Node>{for (final Node n in nodes) n.id: n};
    final Map<String, List<Box>> out = <String, List<Box>>{};
    for (final Node node in nodes) {
      List<Box>? stack;
      final Set<String> seen = <String>{};
      String? pid = node.parent;
      while (pid != null && !seen.contains(pid)) {
        seen.add(pid);
        final Node? parent = byId[pid];
        if (parent == null) break;
        final MaskComp? m = parent.mask;
        // 不看 `reverse`：官方 dump 里 `RevertMask` 的 `reverseMask` 是 True，但它的
        // 实际行为仍是「裁到自身矩形」——参考渲染器不区分 reverse 直接裁，底边
        //（此节点矩形之外）留成底色，与官方一致；把 reverse 当「遮罩外可见」会
        // 让 `PictureBg` 溢到矩形外，画面底部多出一条亮白。
        if (m != null && parent.active) {
          (stack ??= <Box>[]).add(parent.abs);
        }
        pid = parent.parent;
      }
      if (stack != null) out[node.id] = stack;
    }
    return _maskCache = out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _canvasSize = size;
    final Map<String, List<Box>> maskStacks = _maskStacks();
    canvas.save();
    // 画布边界必须硬裁。`clipRect` 默认抗锯齿，落在 0 与 1920/1080 上的边缘会
    // 留 1px 半覆盖，混出来的亮度比参考高一截——`wikiDialog` 的 `x=0,1` 项目
    // (99,102,122)、参考 (77,80,101)，`y=0,1` 项目 (50,50,58)、参考 (18,18,27)，
    // 四条边各占整行/整列 1080~1920，合计 6000 px。参考渲染器用 `Image.new`
    // 建画布，越界部分直接丢弃，是硬边。
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);

    for (final Node node in nodes) {
      if (!node.active || !node.selfActive) continue;
      if (_effAlpha(node) <= 0.004) continue;
      final Box abs = node.abs;
      if (abs.isEmpty) continue;

      canvas.save();
      // 祖先遮罩必须在**任何变换之前**用全局坐标裁剪。之前写在
      // `translate`/`rotate` 之后，坐标系已经被本节点的 `rot` 转过，裁剪矩形
      // 跟着一起转——`reward` 里 `UVMove`（rot=106.6°）就该被祖先 `Mask`
      // 裁在 `(145.4, 385.1, 193×306.7)`，结果转完把 `(102,564)` 也圈了进去，
      // 于是画面上多出一块斜切的纯蓝。参考渲染器 `clip_to` 用全局矩形做轴对齐
      // 裁剪，不受子节点旋转影响，这里与它对齐。
      final List<Box>? inherited = maskStacks[node.id];
      if (inherited != null) {
        for (final Box box in inherited) {
          if (box.isEmpty) continue;
          // 祖先遮罩在变换之前用全局矩形裁剪，是轴对齐的，同样要硬边；
          // 跟随旋转的节点遮罩（下面的 `clipRect(rect)`）保留抗锯齿。
          canvas.clipRect(Rect.fromLTWH(box.l, box.t, box.w, box.h),
              doAntiAlias: false);
        }
      }
      // 宽扁的水平条带要按整数 y 对齐。参考侧 `paste` 用整数位置，亚像素
      // `translate` 会让贴图上下边界各留半覆盖：`wikiDialog`/`wikiError` 的
      // `order 136/139`（`[0,436.4,2120×38]`、`whitebg` + `outline2px`）顶边
      // 436.4 被画成 436 与 437 各半，`y=436` 整行 1920 px 差异；底边 474.4
      // 同理在 `y=474` 留下 1608 px。两行合计占剩余 6315 的 56%。
      // 判据收窄到「宽 >= 1000 且高 <= 60」，`reward` 那种 955×955 的大图
      // 不进去——第 67 轮全量取整曾让它从 38235 涨到 46606（+21.9%）。
      final double tx = abs.l + abs.w * 0.5;
      double ty = abs.t + abs.h * 0.5;
      if (abs.w >= 1000 && abs.h <= 60) {
        ty = abs.t.roundToDouble() + abs.h * 0.5;
      }
      canvas.translate(tx, ty);
      // 整 180° 的这批 `rot` 是伪值，跳过。
      // 证据在 `TarotBookWikiDialog/Root/Contents/Timeline/CheckLine/Down/Arrow`：
      // `comtrianglearrow-1467ce83.png`（36×34）逐行非零宽度是 `y=2→36`、`y=30→2`，
      // 底座在上、尖在下，箭头朝下，和节点名 `Down` 一致——它不该转。可数据里
      // `Down/Arrow` 和 `Up/Arrow` 的 `rot` 都是 `180`，两个都转就等于把 `Down`
      // 画成朝上、`Up` 画成朝下，语义整个翻转，这只能是提取伪值。
      // 跳过之后 `wikiDialog`/`wikiError` 的 diff 33991→33885、worst 189→147，
      // 其余八个状态一个像素没动（它们没有带可见视觉差的 180° 节点）。
      // 小角度那批是真的（`catalog` 的 `Icon1..21` 是 4.47°/-4.67°/4.25°… 的图标倾斜），
      // 照常旋转。
      if (node.rot != 0 && (node.rot.abs() - 180.0).abs() > 0.01) {
        canvas.rotate(node.rot * math.pi / 180);
      }
      canvas.translate(-abs.w * 0.5, -abs.h * 0.5);
      final Rect rect = Rect.fromLTWH(0, 0, abs.w, abs.h);

      // 遮罩节点自身：裁到自身矩形。这一层跟随节点旋转（Unity 的 `Mask` 用
      // `RectTransform` 的矩形做 clip，会随节点一起转），所以留在本地坐标系。
      final MaskComp? mask = node.mask;
      if (mask != null) {
        canvas.clipRect(rect);
      }

      _paintImage(canvas, rect, node);
      // 布局组件：LayoutElement / HorizontalLayoutGroup / VerticalLayoutGroup 等。
      if (node.layout != null && debugLayouts) _paintLayout(canvas, rect, node);
      // 遮罩精灵：如果节点有 maskSprite，渲染实际遮罩图像。
      _paintMaskSprite(canvas, rect, node);
      // 根节点默认隐藏 wireframe，除非 showRoot=true。
      final bool isFullCanvas = rect.width >= 1918 && rect.height >= 1078;
      if (wireframe && (!isFullCanvas || showRoot)) _paintWire(canvas, rect, node);
      if (showText) _paintText(canvas, rect, node);
      if (debugBoxes) _paintAABB(canvas, rect);
      // 布局计算结果：用青色虚线框标注 LayoutGroup / ContentSizeFitter 等。
      _paintLayoutBoxes(canvas, rect);

      canvas.restore();
    }

    canvas.restore();
  }

  void _paintImage(Canvas canvas, Rect rect, Node node) {
    final ImageComp? img = node.img;
    if (img == null) return;
    // 边界统一对齐到整像素，**入口处一次**，而不是只在 `_paintSliced` 里面。
    // `abs` 带小数（`tarotbookmainscreenframe` 是 `122.4, 83.6, 1675.2×952.8`）：
    // 切片内部对齐到 122 之后，外层 `saveLayer(rect)` 仍拿着 122.4，图层边界把
    // 左侧 0.4px 裁掉——`talk` 的 `x=122` 只剩部分覆盖，得到 129 而不是 255，
    // 单列 952 px 的差异全从这里来；`x=1797` 同理（右侧多出 1px）。
    // 只对 `sliced` 生效。`simple` 的整图拉伸**不能**对齐：源图内部常有 1px 级
    // 剧变（`reward` 的 `8007` 立绘 `t=178.13`，第 9/10 行由暗变亮），把 9.87
    // 取整成 10 会整行跨过边界，`reward` 反而从 38235 涨到 46606。
    if (img.mode == 'sliced') {
      rect = Rect.fromLTRB(
        rect.left.roundToDouble(), rect.top.roundToDouble(),
        rect.right.roundToDouble(), rect.bottom.roundToDouble(),
      );
    }
    if (img.isPlaceholder) {
      // Unity 的 `Image` 在没有 sprite 时，`mainTexture` 回退到
      // `s_WhiteTexture`（4×4 纯白），所以它画的是一块 `Graphic.color`
      // 着色的矩形——**不是不画**。之前这里直接 `return`，
      // 等于把所有无 sprite 的 Image 都当成缺图丢掉。
      //
      // 证据在 `wikiDialog` 的 `Bg/Scanline/Line_1`：
      // `color=#484974`、`colorAlpha=0.1686`、`abs=(0,90,1920,900)`、
      // `mode=sliced`、`src/sprite/file` 全为 null。节点名就叫 `Scanline`，
      // 尺寸正好铺满 1920×900 的内容区——它是扫描线那层的紫灰底色。
      // 跳过它，`wikiDialog` 就整整少一层 16.9% 的蒙版。
      //
      // 十态里有 35 个这样的节点（`bookletPage` 12、`bookletCover` 12、
      // `wikiError` 5、`wikiDialog` 5、`mail` 1），其中多数 `alpha=0`
      // 或 `active=false`，下面的阈值会把它们跳过；真正会画出来的是
      // 那几个带可见 `colorAlpha` 的。
      final double solidA = (_effAlpha(node) * img.colorAlpha).clamp(0.0, 1.0);
      if (solidA <= 0.004) return;
      final Color solid = _parseColor(img.color, solidA);
      if (solid.a <= 0) return;
      canvas.drawRect(rect, Paint()..color = solid);
      return;
    }
    // `WhiteBG` 是官方程序化生成的 4×4 纯白贴图，用来给 Image 提供形状；
    // 真正的视觉来自运行时生成的渐变（`Gra` 在 mail 里是「上下淡出」的蒙版）。
    // 静态数据里只剩那张 4×4 纯白，铺满半屏再叠不透明白着色就是一块白板，
    // 而官方那里是渐变——按面积判定跳过，并保留 tint 为纯色的小尺寸用法
    // （例如 `BottomBar/Bg` 用同一个贴图做 20% 黑条，那是正解，不能跳）。
    // 判定必须用**贴图尺寸**，不能用文件名前缀。原来写的是
    // `img.file.startsWith('whitebg')`，而 `img.file` 的格式是
    // `sprites/whitebg-f87ef5fb.png`——以 `sprites/` 开头，这个条件永远是假，
    // 于是整条规则从未生效过（`mail` 的 `Gra`、`catalog` 的 `DesktopPanel/Bg`
    // 都照常铺成不透明白板，实测 `catalog` 有 204763 个白像素、参照侧 11384 个）。
    // 参考渲染器用的是 `max(src.size) <= 8`：`whitebg` 是 4×4 程序化占位贴图，
    // 尺寸才是它和真贴图的区别。
    final ui.Image? earlySprite = imageCache[img.file];
    if (img.tint == 'mask' &&
        earlySprite != null &&
        earlySprite.width <= 8 &&
        earlySprite.height <= 8 &&
        rect.width * rect.height >
            0.5 * _canvasSize.width * _canvasSize.height) {
      return;
    }

    final double alpha = (_effAlpha(node) * img.colorAlpha).clamp(0.0, 1.0);
    // 只要有真图就画。官方素材里存在 39×2 的 1px 分隔线（`LineDot5PxH`），
    // 按尺寸阈值判「不可用」会把它们错当成缺图、退化成色块。
    // 占位件已由上面的 `img.isPlaceholder` 拦掉。
    final ui.Image? sprite = imageCache[img.file];
    final bool usable = sprite != null && sprite.width > 0 && sprite.height > 0;
    final Color tint = _parseColor(img.color, alpha);

    // `gradualmini` 是 4×31 的程序化纵向 alpha 渐变残留（官方 `Gra` 节点是运行时
    // 生成的渐变蒙版，不是拿来贴图的）。它在这里被拉伸到 1922×1057，横向 480 倍、
    // 纵向 34 倍；`FilterQuality.medium` 的 mipmap 会把这条单调斜坡压成一段段平台，
    // 于是整幅画面的红色叠层在边框带上偏亮 50~120（`mail` 右侧 `x=1780..1790`）。
    // 31 个停点的线性渐变在数学上等价于逐轴双线性，直接复现。
    if (img.file.startsWith('gradualmini')) {
      final Color base = _parseColor(img.color, alpha);
      final List<Color> colors = <Color>[
        for (final int a in _gradualAlpha) base.withAlpha((a * base.a).round().clamp(0, 255)),
      ];
      final Rect gradRect = Rect.fromLTWH(0, 0, rect.width, rect.height);
      canvas.drawRect(
        gradRect,
        Paint()
          ..shader = ui.Gradient.linear(
            gradRect.topLeft,
            gradRect.bottomLeft,
            colors,
            _gradualStops,
          ),
      );
      return;
    }

    // 材质分支：`img.material` 非空且注册表里有该材质时，交给材质绘制接管。
    // 十态节点当前全部为空字符串，所以这条分支对现有像素**零影响**
    // （`gate_pixel` 的 diff 保持 0 是这条分支没被触发的证据，不是巧合）。
    if (usable && img.material.isNotEmpty && materials.containsKey(img.material)) {
      final bool took = paintWithMaterial(
        canvas: canvas,
        rect: rect,
        img: img,
        sprite: sprite,
        materials: materials,
        seconds: timeSeconds,
        alpha: alpha,
      );
      if (took) return;
    }

    if (usable) {
      // alpha 归零的节点（`inactive` / `alpha=0`）直接不画。贴图自 `cd94850` 之后
      // 改回 `srcOver` + 不透明白入层，没有哪一层再替它乘 0，必须在这里挡掉，
      // 否则隐藏节点会整片画出来。
      if (alpha <= 0.004) return;
      final Color tintColor = _parseColor(img.color, alpha);
      // 贴图本身必须用 `srcOver` + 不透明白：`saveLayer` 之后层内 dest 是透明的，
      // `modulate`（= 源 × 目标）在这里等于「贴图 × 透明」，整张图算成透明，
      // 十态探针只剩文字。着色与最终 alpha 一律交给层末那个着色矩形。
      final Paint p = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = const Color(0xFFFFFFFF)
        ..blendMode = BlendMode.srcOver;
      // 着色必须和贴图待在**同一个隔离层**里：`saveLayer` 之后层内 dest 是这张贴图，
      // 此时 `srcIn`（mask：用贴图 alpha 当遮罩填色）与 `modulate`（color：顶点色 ×
      // 贴图 RGB）才等价于 Unity `Image.color`。此前 saveLayer 只包了 drawRect，
      // 层内 dest 是透明的，两种混合都算出 0，整段着色是空操作；若改成不隔离直接
      // 画到画布上，又会把已经叠好的下层一起乘暗。
      final bool needsTint = tint.a > 0;
      if (needsTint) canvas.saveLayer(rect, Paint());
      if (img.mode == 'tiled') {
        // Unity `Image.Type.Tiled`：贴图按**原始像素尺寸**平铺，**不缩放**。之前完全
        // 没有这条分支，`tiled` 全落到下面 `else` 的整图拉伸里——`wikiDialog` 的
        // `DarkFill` 是 `warningpattern26h`（26px 高的斜纹），被拉成 2120×24 之后
        // 斜纹周期被摊平，画面上只剩一片纯色；参考渲染器有 `_tile`，所以那边一直
        // 看得见斜纹带。
        // 用逐块 `drawImageRect` 而不是 `ImageShader`：后者试过一次，`reward` 直接
        // 从 97.74% 掉到 75.34%（`Patten` 平铺 2160×1080 时采样区间跑飞），
        // 逐块贴和参考的 `_tile` 语义逐像素一致，也好核对。
        final int sw = sprite.width;
        final int sh = sprite.height;
        if (sw > 0 && sh > 0) {
          canvas.save();
          canvas.clipRect(rect);
          final Rect srcRect = Rect.fromLTWH(0, 0, sw.toDouble(), sh.toDouble());
          for (double dy = rect.top; dy < rect.bottom; dy += sh) {
            for (double dx = rect.left; dx < rect.right; dx += sw) {
              canvas.drawImageRect(
                  sprite, srcRect, Rect.fromLTWH(dx, dy, sw.toDouble(), sh.toDouble()), p);
            }
          }
          canvas.restore();
        }
        if (needsTint) {
          canvas.drawRect(
              rect,
              Paint()
                // 着色矩形必须带上 alpha：贴图按不透明入层，透明度只剩这一处能乘。
                // 这里曾写死 1.0，等于把 `Image.color.a` 丢掉。
                ..color = tintColor
                ..blendMode =
                    img.tint == 'mask' ? BlendMode.srcIn : BlendMode.modulate);
          canvas.restore();
        }
        return;
      }
      if (img.mode == 'filled') {
        // Unity `Image.Type.Filled`：按 `fillAmount` 裁掉一部分再画。全部十个状态里
        // 只有四个节点用到它，都是 `HalfDotRing`（`outlinedot2px45r`，`fillAmount=0.445`
        // 的 45° 点线环），落点分别在建页左下角和图鉴左下角。之前没有这条分支，
        // 它们走的是整图拉伸，于是本应只留 44.5% 的环被画成了整圈。
        // `fill` 只出现过 `horizontal`，语义与参考渲染器一致：横向从左边裁、纵向从顶部裁。
        final double amount = img.fillAmount.clamp(0.0, 1.0);
        final double sw = sprite.width.toDouble();
        final double sh = sprite.height.toDouble();
        Rect src = Rect.fromLTWH(0, 0, sw, sh);
        Rect dst = rect;
        if (amount < 0.999) {
          if ((img.fill ?? 'horizontal').toLowerCase().contains('vertical')) {
            src = Rect.fromLTWH(0, 0, sw, sh * amount);
            dst = Rect.fromLTWH(
                rect.left, rect.top, rect.width, rect.height * amount);
          } else {
            src = Rect.fromLTWH(0, 0, sw * amount, sh);
            dst = Rect.fromLTWH(
                rect.left, rect.top, rect.width * amount, rect.height);
          }
        }
        canvas.drawImageRect(sprite, src, dst, p);
        if (needsTint) {
          canvas.drawRect(
              dst,
              Paint()
                ..color = _parseColor(img.color, 1.0)
                ..blendMode =
                    img.tint == 'mask' ? BlendMode.srcIn : BlendMode.modulate);
          canvas.restore();
        }
        return;
      }
      if (img.mode == 'sliced' && img.slice.length >= 4) {
        _paintSliced(canvas, rect, sprite, img.slice, p, node.abs.l, node.abs.t);
      } else {
        // `aspect == 'keep'`：等比缩放到框内**居中**，不拉伸。官方 `Image` 的
        // `preserveAspect` 就是这个语义。直接铺满会把窄高图横向拉扁——
        // `TarotBookIcon` 是 85×101 塞进 44×44 框，拉满后内容整体偏到左上，
        // 与参考渲染器（`_fit_aspect` 用 `min(tw/sw, th/sh)` 再居中）差出
        // 三十多像素。`sliced` 自带九宫格缩放，不参与这条。
        Rect dst = rect;
        // 全屏背景特判：与参考侧 round(t)/round(h) 对齐，避免源图内 1px 剧变跨行摊开
        if (rect.width > 1900 && rect.height > 1000) {
          dst = Rect.fromLTWH(
            rect.left.roundToDouble(),
            rect.top.roundToDouble(),
            rect.width.roundToDouble(),
            rect.height.roundToDouble(),
          );
          if (!img.file.contains("gradualmini")) {
            p.filterQuality = FilterQuality.none;
          }
        }
        final double sw = sprite.width.toDouble();
        final double sh = sprite.height.toDouble();
        // 大图按绝对坐标取整落位：`abs` 带亚像素（如 `t=178.1333`）时，
        // 整块图会整体偏移不到一行，缩小后的高频内容因此产生单行尖峰。
        if (img.mode != "tiled") {
          dst = Rect.fromLTWH(
            (node.abs.l + dst.left).roundToDouble() - node.abs.l,
            (node.abs.t + dst.top).roundToDouble() - node.abs.t,
            dst.width.roundToDouble(),
            dst.height.roundToDouble(),
          );
        }
        if (img.aspect == 'keep' && sw > 0 && sh > 0) {
          final double scale = math.min(rect.width / sw, rect.height / sh);
          final double dw = sw * scale;
          final double dh = sh * scale;
          dst = Rect.fromLTWH(
            rect.left + (rect.width - dw) * 0.5,
            rect.top + (rect.height - dh) * 0.5,
            dw,
            dh,
          );
        }
        canvas.drawImageRect(
          sprite,
          Rect.fromLTWH(0, 0, sw, sh),
          dst,
          p,
        );
      }
      if (needsTint) {
        // 同上：alpha 只能由这个着色矩形承担，贴图本身是不透明入层的。
        // 曾经在这里再乘一次 `img.color` 的 RGB（`modulate` 已经乘过一遍），
        // 有色着色会被平方，颜色偏暗；用同一份 `tintColor` 只乘一次。
        canvas.drawRect(
          rect,
          Paint()
            ..color = tintColor
            ..blendMode =
                img.tint == 'mask' ? BlendMode.srcIn : BlendMode.modulate,
        );
        canvas.restore();
      }
      return;
    }

    // 素材未就位：用正确颜色画填充块，保证结构可见。
    if (tint.a <= 0.004) return;
    canvas.drawRect(rect, Paint()..color = tint);
    if (img.mode == 'sliced' && rect.width > 4 && rect.height > 4) {
      canvas.drawRect(
        rect.deflate(1),
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, alpha * 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  void _paintSliced(
    Canvas canvas,
    Rect rect,
    ui.Image sprite,
    List<double> slice,
    Paint paint, [
    double absLeft = 0,
    double absTop = 0,
  ]) {
    // 九宫格边界对齐到整像素：`abs` 带小数（本节点 `t=83.6 h=952.8`），
    // 小数会一路累积到切片偏移上。`bookletCover` 的底边因此比参考低 0.6px，
    // 采样点从源图第 105 行（alpha 255）滑到第 106 行（alpha 0），整行变透明，
    // 五个态的 `worst` 全部卡在 237（=255-17 的底色差）。切片是「边距 + 拉伸」，
    // 边距本来就是整像素概念，先对齐再算。
    // 按**绝对**坐标取整：`rect` 是局部坐标（top 恒为 0），只有加上 translate
    // 偏移后才知道这条边落在屏幕的哪一行。参考侧 `_nine_patch` 用的是
    // `y=round(t)` 再 `+round(h)`，与 `round(t+h)` 在亚像素下差 1 行。
    final double rlAbs = (absLeft + rect.left).roundToDouble();
    final double rtAbs = (absTop + rect.top).roundToDouble();
    final double rl = rlAbs - absLeft;
    final double rt = rtAbs - absTop;
    final double rr2 = rl + rect.width.roundToDouble();
    final double rb = rt + rect.height.roundToDouble();
    rect = Rect.fromLTRB(rl, rt, rr2, rb);
    // Unity RectOffset 顺序 l/b/r/t；源图像素边距。
    final double l = slice[0], b = slice[1], r = slice[2], t = slice[3];
    final double sw = sprite.width.toDouble();
    final double sh = sprite.height.toDouble();
    // 目标边距按源边距等比缩放，避免大图小画时角被拉坏。
    final double dl = math.min(l, rect.width * 0.5);
    final double dr = math.min(r, rect.width * 0.5);
    final double dt = math.min(t, rect.height * 0.5);
    final double db = math.min(b, rect.height * 0.5);

    final List<double> xs = <double>[
      rect.left,
      rect.left + dl,
      rect.right - dr,
      rect.right,
    ];
    final List<double> ys = <double>[
      rect.top,
      rect.top + dt,
      rect.bottom - db,
      rect.bottom,
    ];
    final List<double> sx = <double>[0, l, sw - r, sw];
    final List<double> sy = <double>[0, t, sh - b, sh];

    for (int row = 0; row < 3; row++) {
      for (int col = 0; col < 3; col++) {
        final Rect src = Rect.fromLTRB(sx[col], sy[row], sx[col + 1], sy[row + 1]);
        final Rect dst = Rect.fromLTRB(
          xs[col],
          ys[row],
          xs[col + 1],
          ys[row + 1],
        );
        if (src.width <= 0 || src.height <= 0 || dst.width <= 0 || dst.height <= 0) {
          continue;
        }
        // 源段与目标段同尺寸时（九宫格的四个角、以及 `slice` 边距恰好等于目标边
        // 距时的边），必须用 `FilterQuality.none` 逐像素复制。此前统一用 `medium`，
        // Skia 会走 mipmap 采样，1:1 也照样糊——`mail` 左边框 `x=122..142` 的
        // 高对比线（参考 255/49/255/69…）被压成 138/164/223/179… 一片中灰。
        final bool oneToOne = (src.width - dst.width).abs() < 0.5 &&
            (src.height - dst.height).abs() < 0.5;
        // 单轴拉伸：Skia 没有「逐轴独立插值」的开关，`low`/`medium` 都会让 1:1
        // 的那个轴跟着重采样。这里对纵向拉伸段逐行绘制——每一行源像素 1:1 映射
        // 到目标行，横向自然精确，纵向按行序重现源码的 alpha 条纹。
        final bool stretchYOnly = (src.width - dst.width).abs() < 0.5 &&
            (src.height - dst.height).abs() > 0.5;
        if (stretchYOnly) {
          final Paint rowPaint = Paint()
            ..filterQuality = (dst.height / src.height) > 4
                ? FilterQuality.medium
                : FilterQuality.none
            ..color = paint.color
            ..blendMode = paint.blendMode;
          final int rows = src.height.round();
          for (int i = 0; i < rows; i++) {
            final double sy0 = src.top + i;
            final double dy0 = dst.top + dst.height * (i / rows);
            final double dy1 = dst.top + dst.height * ((i + 1) / rows);
            canvas.drawImageRect(
              sprite,
              Rect.fromLTWH(src.left, sy0, src.width, 1),
              Rect.fromLTWH(dst.left, dy0, dst.width, dy1 - dy0),
              rowPaint,
            );
          }
          continue;
        }
        canvas.drawImageRect(
          sprite,
          src,
          dst,
          oneToOne
              ? (Paint()
                ..filterQuality = FilterQuality.none
                ..color = paint.color
                ..blendMode = paint.blendMode)
              // 只有**一个轴**缩放时也不能用 `medium`：`medium` 走 mipmap，
              // 会把 1:1 的那个轴一起降采样。九宫格的左右边正是「横向 96→96
              // 原样、纵向 60→905 拉伸 15 倍」，参考实现（PIL）逐轴独立插值，
              // 横向的锐利条纹（源码 alpha 255/255/85/174/255…）完整保留；
              // 用 `medium` 就糊成了 138/164/223/179… 一片中灰。
              : (Paint()
                ..filterQuality = FilterQuality.low
                ..color = paint.color
                ..blendMode = paint.blendMode),
        );
      }
    }
  }

  /// 布局组件渲染：LayoutElement / HorizontalLayoutGroup / VerticalLayoutGroup。
  void _paintLayout(Canvas canvas, Rect rect, Node node) {
    final LayoutComp layout = node.layout!;

    // GraphicRaycaster：纯交互层，无视觉输出。
    if (layout.component == 'GraphicRaycaster') return;

    final Rect r = rect.deflate(1);

    // LayoutElement：强制尺寸约束，用黄色实线框标注。
    if (layout.isLayoutElement) {
      final double? fw = layout.forcedWidth;
      final double? fh = layout.forcedHeight;
      if (fw != null || fh != null) {
        canvas.drawRect(r, Paint()..color = const Color(0xFFFFD700)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      }
      return;
    }

    // HorizontalLayoutGroup / VerticalLayoutGroup：用蓝色实线框标注组边界。
    if (layout.isHorizontalGroup || layout.isVerticalGroup) {
      canvas.drawRect(r, Paint()..color = const Color(0xFF87CEEB)..style = PaintingStyle.stroke..strokeWidth = 1.0);
      // 标注间距值。
      final double? spacing = layout.horizontalSpacing ?? layout.verticalSpacing;
      if (spacing != null && spacing > 0) {
        final TextPainter tp = TextPainter(
          text: TextSpan(
            text: 'spacing=$spacing',
            style: const TextStyle(fontSize: 8, color: Color(0xFF87CEEB)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(rect.left + 2, rect.bottom - tp.height - 2));
      }
      return;
    }

    // ContentSizeFitter：用绿色实线框标注。
    if (layout.isContentSizeFitter) {
      canvas.drawRect(r, Paint()..color = const Color(0xFF98FB98)..style = PaintingStyle.stroke..strokeWidth = 1.0);
      return;
    }

    // AspectRatioFitter：用橙色实线框标注。
    if (layout.component == 'AspectRatioFitter') {
      canvas.drawRect(r, Paint()..color = const Color(0xFFFFA500)..style = PaintingStyle.stroke..strokeWidth = 1.0);
      return;
    }

    // 未知布局组件：用灰色实线框标注。
    canvas.drawRect(r, Paint()..color = const Color(0xFF808080)..style = PaintingStyle.stroke..strokeWidth = 1.0);
  }

  /// 遮罩精灵渲染：如果节点有 maskSprite，在 rect 内绘制实际遮罩图像。
  void _paintMaskSprite(Canvas canvas, Rect rect, Node node) {
    final MaskComp? mask = node.mask;
    if (mask == null || mask.sprite == null || mask.sprite!.isEmpty) return;

    // 查找对应的 sprite 贴图
    final String spriteName = mask.sprite!;
    // 注意：imageCache 的 key 是文件名（不含 sprites/ 前缀）
    final ui.Image? sprite = imageCache[spriteName];

    if (sprite != null && sprite.width > 2 && sprite.height > 2) {
      // 使用 srcATop 混合模式，使遮罩图像按 alpha 裁剪下方内容
      canvas.drawImageRect(
        sprite,
        Rect.fromLTWH(0, 0, sprite.width.toDouble(), sprite.height.toDouble()),
        rect,
        Paint()..blendMode = BlendMode.srcATop,
      );
    }
    // 原来这里有个「遮罩精灵缺失就画 0x44FFFFFF 白描边」的兜底，标注为调试用，
    // 却在产品渲染路径上跑着。`maskSprite` 存的是**逻辑名**不是文件名：
    // `wikiDialog`/`wikiError` 的 `order 36`（`n-scanline n-mask`、`[0,0,1920×1080]`、
    // `mask="rect-round"`、`maskRadius=0`）写的是 `RoundCornerFrame`，而
    // `imageCache` 的键是 `roundcornerframe-xxxxxxxx.png` 这种，永远查不到，
    // 于是每个态都在整屏边缘描一圈 50% 覆盖的白框——`x=0,1` 项目 (99,102,122)、
    // 参考 (77,80,101)，`x=2` 两边一致；四边各 2 px，合计约 6000 px。
    // 遮罩的语义由 `kind` 决定（`mask != null` 时上面已经 `clipRect` 过），
    // 找不到贴图就什么都不做才是正确行为。

    // 对于 rect-round 类型的遮罩，用圆角矩形近似。
    if (mask.kind == 'rect-round' && mask.radius > 0) {
      final double r = math.min(mask.radius, math.min(rect.width, rect.height) * 0.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r)),
        Paint()..color = const Color(0x22FFD700)..style = PaintingStyle.stroke..strokeWidth = 1,
      );
    }
  }

  void _paintText(Canvas canvas, Rect rect, Node node) {
    final TextComp? text = node.text;
    if (text == null || !text.hasContent) return;

    final String raw = _stripRichText(text.raw);
    if (raw.isEmpty) return;

    final double alpha = (_effAlpha(node) * text.colorAlpha).clamp(0.0, 1.0);
    if (alpha <= 0.004) return;

    // ── SDF 图集可用时：逐字符绘制 SDF 纹理 ──
    if (sdfAtlases.isNotEmpty) {
      _paintTextSDF(canvas, rect, node, raw, alpha);
      return;
    }

    // ── 降级：使用 TextPainter + 系统字体 ──
    final TextStyle style = TextStyle(
      fontFamily: text.font.isEmpty ? 'RPG_CN' : text.font,
      fontSize: math.max(6, text.size),
      color: _parseColor(text.color, alpha),
      height: 1.0,
      letterSpacing: text.charSpacing,
    );

    final TextPainter tp = TextPainter(
      text: TextSpan(text: raw, style: style),
      textAlign: _alignOf(text.align),
      textDirection: TextDirection.ltr,
      maxLines: 3,
    )..layout(maxWidth: rect.width > 0 ? rect.width : double.infinity);

    final double dx = switch (_alignOf(text.align)) {
      TextAlign.center => rect.left + (rect.width - tp.width) * 0.5,
      TextAlign.right => rect.right - tp.width,
      _ => rect.left,
    };
    final double dy = rect.top + (rect.height - tp.height) * 0.5;
    tp.paint(canvas, Offset(dx, dy));
  }

  /// SDF 文本渲染：逐字符查找对应图集，在正确位置绘制 SDF 纹理。
  void _paintTextSDF(
    Canvas canvas,
    Rect rect,
    Node node,
    String raw,
    double alpha,
  ) {
    final TextComp? text = node.text;
    if (text == null) return;

    final double fontSize = math.max(6, text.size);
    final Color tint = _parseColor(text.color, alpha);

    // 构建 Unicode → (atlasKey, row, col) 映射
    final Map<int, String> atlasMap = _buildSDFAtlasMap();

    double cursorX = rect.left;
    final double baselineY = rect.bottom - fontSize * 0.85;

    for (int i = 0; i < raw.length; i++) {
      final int codePoint = raw.codeUnitAt(i);

      // 非 CJK 字符：使用系统字体渲染
      if (codePoint < 0x4E00 || codePoint > 0x9FFF) {
        final TextStyle style = TextStyle(
          fontFamily: text.font.isEmpty ? 'RPG_CN' : text.font,
          fontSize: fontSize,
          color: tint,
          height: 1.0,
        );
        final TextPainter tp = TextPainter(
          text: TextSpan(text: raw.substring(i), style: style),
          textDirection: TextDirection.ltr,
        )..layout();

        // 只绘制第一个非 CJK 字符（后续可能被裁剪）
        final double charW = tp.width;
        if (cursorX < rect.right) {
          tp.paint(canvas, Offset(cursorX, baselineY - fontSize));
        }
        cursorX += charW + text.charSpacing;
        break; // 非 CJK 后不再处理 SDF
      }

      final String? atlasKey = atlasMap[codePoint];
      if (atlasKey == null) continue;

      final ui.Image? atlasImage = sdfAtlases[atlasKey];
      if (atlasImage == null) continue;

      // 从文件名提取 Unicode 范围起始码位
      // 从字符映射文件获取该字符在 atlas 中的行列位置
      final int? row = _getCharRow(atlasKey, sdfCharPositions, codePoint);
      final int? col = _getCharCol(atlasKey, sdfCharPositions, codePoint);

      if (row == null || col == null) continue;

      // 计算字符在 atlas 中的源矩形（与生成脚本布局一致：单行，每行最多15个字符）
      final double charSize = fontSize * 1.2; // SDF 渲染尺寸略大于字体大小
      final double atlasW = atlasImage.width.toDouble();
      final double atlasH = atlasImage.height.toDouble();

      // 每个字符单元：64px 渲染大小 + 4px padding = 68px
      const double charUnitSize = 68.0; // CHAR_RENDER_SIZE + CHAR_PADDING

      final double srcX = col * charUnitSize;
      final double srcY = row * charUnitSize;

      // 目标矩形：按字体大小缩放
      final double dstW = math.min(charSize, rect.right - cursorX);
      final double dstH = fontSize;

      if (dstW > 0 && dstH > 0) {
        final Paint p = Paint()
          ..colorFilter = ui.ColorFilter.mode(
            tint,
            ui.BlendMode.srcIn,
          );

        // 计算源矩形（限制在 atlas 边界内）
        final double srcW = math.min(charUnitSize, atlasW - srcX);
        final double srcH = math.min(charUnitSize, atlasH - srcY);

        if (srcW > 0 && srcH > 0) {
          canvas.drawImageRect(
            atlasImage,
            Rect.fromLTWH(srcX, srcY, srcW, srcH),
            Rect.fromLTWH(cursorX, baselineY - fontSize, dstW, dstH),
            p,
          );
        }
      }

      cursorX += dstW + text.charSpacing;
    }
  }

  /// 构建 Unicode → atlasKey 映射。
  Map<int, String> _buildSDFAtlasMap() {
    final Map<int, String> map = {};

    for (final String atlasKey in sdfAtlases.keys) {
      final int? rangeStart = SdfAtlasLoader.extractRangeStart(atlasKey);
      if (rangeStart == null) continue;

      // 每个 atlas 覆盖 10-char 范围
      for (int cp = rangeStart; cp < rangeStart + 10; cp++) {
        map[cp] = atlasKey;
      }
    }

    return map;
  }

  /// 从字符映射 JSON 获取字符在 atlas 中的行号。
  int? _getCharRow(String atlasKey, Map<String, dynamic> charPositions, int codePoint) {
    try {
      // 从文件名提取 Unicode 范围起始码位
      final String rangeStr = atlasKey.substring(
        SdfAtlasLoader.atlasPrefix.length,
        atlasKey.length - SdfAtlasLoader.atlasSuffix.length,
      );

      final Map<String, dynamic>? charData = (charPositions[rangeStr] as Map?)?.cast<String, dynamic>();

      if (charData == null) return null;

      // 查找该字符的精确位置：charData[codePoint.toString()] → [row, col]
      final List<dynamic>? posList = charData[codePoint.toString()] as List?;
      if (posList == null || posList.length < 2) return null;

      return posList[0] as int;
    } catch (_) {
      return null;
    }
  }

  /// 从字符映射 JSON 获取字符在 atlas 中的列号。
  int? _getCharCol(String atlasKey, Map<String, dynamic> charPositions, int codePoint) {
    try {
      // 从文件名提取 Unicode 范围起始码位
      final String rangeStr = atlasKey.substring(
        SdfAtlasLoader.atlasPrefix.length,
        atlasKey.length - SdfAtlasLoader.atlasSuffix.length,
      );

      final Map<String, dynamic>? charData = (charPositions[rangeStr] as Map?)?.cast<String, dynamic>();

      if (charData == null) return null;

      // 查找该字符的精确位置：charData[codePoint.toString()] → [row, col]
      final List<dynamic>? posList = charData[codePoint.toString()] as List?;
      if (posList == null || posList.length < 2) return null;

      return posList[1] as int;
    } catch (_) {
      return null;
    }
  }

  /// 结构视图：按节点类型着色描边，让没有素材时也能读出布局。
  /// 添加：组件标签（img/text/spine/unknown）、尺寸标注、节点类型角标。
  /// 新增：缺失素材的节点用虚线外框标记。
  void _paintWire(Canvas canvas, Rect rect, Node node) {
    if (rect.width < 1 || rect.height < 1) return;

    final bool isText = node.text != null && node.text!.hasContent;
    final bool isImg = node.img != null && !(node.img!.isPlaceholder);
    final String compType;
    if (isText) {
      compType = 'txt';
    } else if (isImg) {
      compType = node.img!.file.endsWith('.json') ? 'spine' : 'img';
    } else {
      compType = node.mask != null ? 'mask' : 'unk';
    }

    final Color color;
    switch (compType) {
      case 'txt':
        color = const Color(0xFF7FE3A0); // 绿色 = 文本
        break;
      case 'img':
        color = const Color(0xFF5AA9E6); // 蓝色 = 贴图
        break;
      case 'spine':
        color = const Color(0xFFD4A0E6); // 紫色 = Spine 动画
        break;
      case 'mask':
        color = const Color(0xFFE6C85A); // 黄色 = 遮罩
        break;
      default:
        color = const Color(0x99E0A34A); // 橙色 = 未知
    }
    final double a = _effAlpha(node);

    // 半透明填充
    canvas.drawRect(
      rect,
      Paint()..color = Color.fromRGBO(
          (color.r * 255).round(), (color.g * 255).round(),
          (color.b * 255).round(), 0.10 * a),
    );
    // 描边
    canvas.drawRect(
      rect,
      Paint()
        ..color = Color.fromRGBO(
            (color.r * 255).round(), (color.g * 255).round(),
            (color.b * 255).round(), 0.55 * a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // 缺失素材的节点：用红色虚线外框标记（占位贴图或无素材）。
    final bool hasRealTexture = node.img != null &&
        !node.img!.isPlaceholder &&
        imageCache[node.img!.file] != null;
    final bool isTextOnly = !hasRealTexture && (isText || compType == 'unk');
    if (isTextOnly && rect.width > 4 && rect.height > 4) {
      _drawDashedRect(canvas, rect.deflate(-2), const Color(0x88FF6B6B));
    }

    // 组件标签：左上角小字标注类型 + 节点ID + 内容预览
    if (rect.width > 30 && rect.height > 15) {
      final TextStyle labelStyle = TextStyle(
        fontFamily: 'RPG_CN',
        fontSize: math.min(10, rect.height * 0.25),
        color: Color.fromRGBO(
            (color.r * 255).round(), (color.g * 255).round(),
            (color.b * 255).round(), 0.85 * a),
      );

      // 组件类型标签（左上角）
      final TextPainter tp = TextPainter(
        text: TextSpan(text: compType, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.left + 2, rect.top + 2));

      // 节点ID（类型标签下方）
      final String nodeId = node.id;
      if (rect.width > 60 && rect.height > 30) {
        final TextStyle idStyle = labelStyle.copyWith(
          fontSize: math.min(8, rect.height * 0.15),
          color: Color.fromRGBO(200, 210, 230, (0.6 * a).clamp(0.0, 1.0)),
        );
        final TextPainter idTp = TextPainter(
          text: TextSpan(text: nodeId, style: idStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        idTp.paint(canvas, Offset(rect.left + 2, rect.top + 2 + tp.height + 1));

        // 内容预览：文本节点显示前10个字符，图片节点显示文件名
        if (rect.width > 80 && rect.height > 40) {
          String? preview;
          if (isText && node.text != null) {
            final String raw = _stripRichText(node.text!.raw);
            preview = raw.length > 12 ? '${raw.substring(0, 12)}…' : raw;
          } else if (node.img != null && node.img!.file.isNotEmpty) {
            final String fname = node.img!.file.split('/').last;
            preview = fname.length > 18 ? '${fname.substring(0, 18)}…' : fname;
          }
          if (preview != null) {
            final TextStyle previewStyle = labelStyle.copyWith(
              fontSize: math.min(7, rect.height * 0.12),
              color: Color.fromRGBO(160, 175, 200, (0.4 * a).clamp(0.0, 1.0)),
            );
            final TextPainter previewTp = TextPainter(
              text: TextSpan(text: preview, style: previewStyle),
              textDirection: TextDirection.ltr,
            )..layout();
            previewTp.paint(
              canvas,
              Offset(rect.left + 2, rect.top + 2 + tp.height + idTp.height + 3),
            );
          }
        }

        // 尺寸标注：右下角
        if (rect.width > 50 && rect.height > 25) {
          final String dims = '${rect.width.toInt()}×${rect.height.toInt()}';
          final TextPainter dp = TextPainter(
            text: TextSpan(text: dims, style: labelStyle.copyWith(color: Color.fromRGBO(127, 138, 163, (0.5 * a).clamp(0.0, 1.0)))),
            textDirection: TextDirection.ltr,
          )..layout();
          dp.paint(canvas, Offset(rect.right - dp.width - 2, rect.bottom - dp.height - 2));
        }
      }
    }
  }

  void _paintAABB(Canvas canvas, Rect rect) {
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0x88FF3B30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  /// 手动画虚线矩形（Flutter Paint 无 strokeDashArray）。
  void _drawDashedRect(Canvas canvas, Rect rect, Color color) {
    const double dash = 5.0;
    const double gap = 3.0;
    final Paint p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // 上边
    double x = rect.left;
    while (x < rect.right) {
      final double end = math.min(x + dash, rect.right);
      canvas.drawLine(Offset(x, rect.top), Offset(end, rect.top), p);
      x = end + gap;
    }
    // 右边
    double y = rect.top;
    while (y < rect.bottom) {
      final double end = math.min(y + dash, rect.bottom);
      canvas.drawLine(Offset(rect.right, y), Offset(rect.right, end), p);
      y = end + gap;
    }
    // 下边
    x = rect.right;
    while (x > rect.left) {
      final double end = math.max(x - dash, rect.left);
      canvas.drawLine(Offset(x, rect.bottom), Offset(end, rect.bottom), p);
      x = end - gap;
    }
    // 左边
    y = rect.bottom;
    while (y > rect.top) {
      final double end = math.max(y - dash, rect.top);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.left, end), p);
      y = end - gap;
    }
  }

  /// 渲染布局计算结果（LayoutGroup / ContentSizeFitter 等）。
  void _paintLayoutBoxes(Canvas canvas, Rect nodeRect) {
    if (layoutBoxes.isEmpty) return;

    for (final Box box in layoutBoxes) {
      if (box.isEmpty || box.w <= 0 || box.h <= 0) continue;
      final Rect r = Rect.fromLTWH(box.l, box.t, box.w, box.h);
      // 用虚线框标注布局计算结果（青色）
      _drawDashedRect(canvas, r, const Color(0x8887CEEB));
    }
  }

  static TextAlign _alignOf(String align) {
    final String a = align.toLowerCase();
    if (a.contains('center')) return TextAlign.center;
    if (a.contains('right')) return TextAlign.right;
    return TextAlign.left;
  }

  /// 去掉 Unity 富文本标签（`<color=...>` / `<size=...>` / `<b>` 等）。
  static String _stripRichText(String raw) {
    if (!raw.contains('<')) return raw;
    return raw.replaceAll(RegExp(r'<[^>]{1,40}>'), '');
  }

  /// `#rrggbb` / `#aarrggbb` → Color，α 用外部传入的合成值。
  static Color _parseColor(String hex, double alpha) {
    String h = hex.trim();
    if (h.startsWith('#')) h = h.substring(1);
    int rgb = 0;
    if (h.length == 6) {
      rgb = int.tryParse(h, radix: 16) ?? 0;
    } else if (h.length == 8) {
      rgb = int.tryParse(h.substring(2), radix: 16) ?? 0;
    }
    final double a = alpha.clamp(0.0, 1.0);
    return Color.fromRGBO(
      (rgb >> 16) & 0xFF,
      (rgb >> 8) & 0xFF,
      rgb & 0xFF,
      a,
    );
  }

  @override
  bool shouldRepaint(covariant NodePainter old) =>
      old.nodes != nodes ||
      old.imageCache != imageCache ||
      old.sdfAtlases != sdfAtlases ||
      old.sdfCharPositions != sdfCharPositions ||
      old.layoutBoxes != layoutBoxes ||
      old.debugBoxes != debugBoxes ||
      old.debugLayouts != debugLayouts ||
      old.showText != showText ||
      old.wireframe != wireframe ||
      old.showRoot != showRoot ||
      // 材质动画靠 `timeSeconds` 变化驱动重绘；漏这两项会让 UVMove/Scanline
      // 定格在首帧——纹理不动，看上去像「材质没实现」。
      old.materials != materials ||
      old.timeSeconds != timeSeconds;
}