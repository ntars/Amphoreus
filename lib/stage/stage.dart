import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../input/handler.dart';
import '../models/box.dart';
import '../models/node.dart';
import '../render/layout.dart';
import '../render/painter.dart';
import '../render/sdf_loader.dart';
import '../render/spine_loader.dart';
import '../render/debug_overlay.dart';
import '../states/state_data.dart';
import 'dart:async' show Timer;

import '../anim/bindings.dart';
import '../anim/clip.dart';
import '../anim/player.dart';
import '../anim/page_flip.dart';
import '../game/star_collector.dart';
import '../models/canvas_comp.dart';
import '../render/material.dart';
import '../dev/log.dart';

/// 1920×1080 固定舞台。
///
/// 缩放语义与 Unity `CanvasScaler` 的
/// `ScaleWithScreenSize + ScreenMatchMode.MatchWidthOrHeight(match = 0.5)` 一致：
/// `scale = sqrt(w / 1920) * sqrt(h / 1080)`（§2.5.1）。
class Stage extends StatefulWidget {
  const Stage({super.key, this.onError});

  /// 可选的错误回调：当子树抛出异常时调用。
  final void Function(Object)? onError;

  static const double refW = 1920;
  static const double refH = 1080;
  static const double match = 0.5;

  @override
  State<Stage> createState() => _StageState();
}

class _StageState extends State<Stage> {
  String _state = 'entrance';
  List<Node> _nodes = const <Node>[];

  /// 当前态的 CanvasScaler 配置（从 `canvas` 块解析）。
  ///
  /// 之前 `Stage.refW/refH/match` 是三个 `static const`，而十态 JSON 里的
  /// `canvas` 块从来没人读——**值恰好相同所以看不出问题**。这是静默一致：
  /// 某个态换了参考分辨率，代码不会跟着变也不会警告，只会画错。
  /// 现在以数据为准，常量只做解析失败时的兜底。
  CanvasComp _canvasCfg = CanvasComp.fallback;
  Map<String, ui.Image> _images = const <String, ui.Image>{};

  /// 本态加载失败的贴图（`img.file` 非空但 `rootBundle` 取不到）。
  ///
  /// 手册 R-AMP-04 / §6.11 A-6 要求「贴图 404 / 字体缺字形 / atlas 缺页 / 动画帧
  /// 缺失 → **立即阻断**，不许降级成占位图」。原来的实现只把这句写成注释
  /// （「缺失的静默跳过（painter 会画色块）」），实际行为是打一条 `tex-miss` 日志
  /// 然后继续画——正是规则禁止的那种降级。
  ///
  /// 注意区分两件不同的事：
  ///   * 节点**本来就没有 sprite**（`img.isPlaceholder`）→ painter 画
  ///     `Graphic.color` 着色矩形，这是 Unity 的 `s_WhiteTexture` 语义，正确；
  ///   * 节点**声明了贴图却加载不到** → 属于素材缺失，必须报错，不能拿色块顶。
  List<String> _missingAssets = const <String>[];
  bool _loading = true;
  String? _error;
  bool _debugBoxes = false;
  bool _wireframe = true;
  bool _showRoot = false; // 是否显示满屏根节点的 wireframe
  bool _showDebugOverlay = false; // 调试覆盖层开关

  final FocusNode _focusNode = FocusNode();

  Map<String, ui.Image> _sdfAtlases = const <String, ui.Image>{};
  Map<String, dynamic> _sdfCharPositions = const <String, dynamic>{};

  // ── 动画播放系统（官方 clip 驱动，bindings.json 决定播哪个）──
  AnimationPlayer? _animPlayer;
  AnimBindings _bindings = AnimBindings.empty;
  Timer? _animTimer;

  /// 当前驱动本态的官方 clip 名（进入态播 FadeIn，其后常驻 Loop）。
  String? _activeClip;

  /// 本态常驻循环 clip（官方 `m_WrapMode=Loop` 的效果层，如呼吸光、闪烁装饰）。
  /// 与 [_activeClip] 同时播放，alpha 叠加到同一批节点上。
  Set<String> _loopClips = <String>{};

  /// 官方 clip 求值出的透明度覆盖表（节点路径 → 乘数），交给 painter。
  Map<String, double> _alphaOverlay = const <String, double>{};

  // ── 翻书动画系统（bookletCover ↔ bookletPage）──
  PageFlipController? _pageFlipController;

  // ── 星图收集系统（star 状态）──
  StarCollector? _starCollector;

  // ── FPS 追踪 ──
  int _frameCount = 0;
  DateTime? _fpsStartTime;
  double _currentFps = 0;

  // ── 导航历史（用于"返回上一状态"）──
  final List<String> _navHistory = <String>[];

  // ── 存档数据（用于保存/加载星图进度）──
  String? _savedArchive;

  /// 冻结动画（`?freeze=1`）：几何/像素基线需要确定性姿态。
  ///
  /// 官方 clip 是时间驱动的，同一构建在不同时刻截图会落在不同帧，
  /// 像素基线就没法做「diff=0」判定。冻结后只画状态数据里的静态姿态。
  bool _frozen = false;

  /// 应用内「关于」页（`?about=1`）：三处声明之一的真实可达入口。
  /// 数据来自 `app/data/about.json`，与 README / THIRD-PARTY.md 逐字一致（R-AMP-13）。
  bool _showAbout = false;
  Map<String, dynamic>? _aboutData;

  @override
  void initState() {
    super.initState();
    // URL fragment 直接指定状态：`#star` / `#catalog` …，便于分享与截图。
    final String frag = Uri.base.fragment;
    if (stateIds.contains(frag)) _state = frag;
    _frozen = Uri.base.queryParameters['freeze'] == '1';
    _showAbout = Uri.base.queryParameters['about'] == '1';
    if (_showAbout) {
      _loadAbout();
    }
    _loadMaterials();
    _load(_state);
  }

  @override
  void dispose() {
    _animTimer?.cancel();
    _pageFlipController?.reset();
    _focusNode.dispose();
    super.dispose();
  }

  /// 更新 FPS 值。
  void _updateFps() {
    if (_fpsStartTime == null) return;
    final Duration elapsed = DateTime.now().difference(_fpsStartTime!);
    if (elapsed.inMilliseconds > 0) {
      setState(() {
        _currentFps = _frameCount / (elapsed.inMilliseconds / 1000.0);
      });
    }
    _frameCount = 0;
    _fpsStartTime = DateTime.now();
  }

  /// 每帧调用（在 build 中）。
  void _tickFrame() {
    _frameCount++;
    // 每 30 帧更新一次 FPS（避免频繁 setState）
    if (_frameCount % 30 == 0) {
      _updateFps();
    }
  }

  /// 启动动画播放定时器（每帧 1/60 秒）。
  void _startAnimTimer() {
    _animTimer?.cancel();
    _animTimer = Timer.periodic(const Duration(milliseconds: 16), (Timer t) {
      // 材质动画（UVMove/Scanline 的 UV 相位）随时间推进。
      // 冻结模式下锁死在 0：`gate_pixel` 要的是可复现的同一帧。
      final bool advanceMaterial = _materials.isNotEmpty && !_frozen;
      if (advanceMaterial) _materialSeconds += 16 / 1000.0;

      final AnimationPlayer? player = _animPlayer;
      if (player == null) {
        // 没有 clip 也要重绘，否则材质相位变了画面不动。
        if (advanceMaterial && mounted) setState(() {});
        return;
      }
      player.tick(16 / 1000.0);

      final String? name = _activeClip;
      if (name == null) return;
      final ClipInstance? inst = player.instances[name];
      if (inst == null) return;
      if (inst.playState != PlayState.playing) {
        // 一次性 clip 播完后保留终值，循环 clip 从头再来（官方 Loop 段）。
        if (inst.clip.loop) {
          inst.reset();
          inst.playState = PlayState.playing;
        }
      }
      final Map<String, double> next = <String, double>{..._overlayFrom(inst)};
      for (final String loopName in _loopClips) {
        final ClipInstance? loopInst = player.instances[loopName];
        if (loopInst == null) continue;
        next.addAll(_overlayFrom(loopInst));
      }
      if (!mounted) return;
      setState(() => _alphaOverlay = next);
    });
  }

  /// 把 clip 当前帧的 `m_Alpha` 曲线落到本态节点上（路径后缀匹配）。
  ///
  /// 官方曲线的 path 是相对 animator 根的路径，节点路径带根名前缀，因此用后缀匹配。
  /// 空 path 表示 animator 根自身，只作用到顶层节点（就是那个根），
  /// 不能当作「整页所有节点一起淡」——子节点各自的淡入在 clip 里有独立曲线。
  Map<String, double> _overlayFrom(ClipInstance inst) {
    final Map<String, Map<String, double>> values =
        inst.clip.evaluateAttributed(inst.currentTime);
    if (values.isEmpty) return const <String, double>{};

    final Map<String, double> out = <String, double>{};
    for (final MapEntry<String, Map<String, double>> entry in values.entries) {
      final double? alpha = entry.value['m_Alpha'];
      if (alpha == null) continue;
      final String path = entry.key;
      if (path.isEmpty) {
        for (final Node n in _nodes) {
          if (!n.path.contains('/')) out[n.path] = alpha;
        }
        continue;
      }
      final String needle = '/$path';
      for (final Node n in _nodes) {
        if (n.path == path || n.path.endsWith(needle)) out[n.path] = alpha;
      }
    }
    return out;
  }

  /// 进入某态时按官方绑定起播：FadeIn → 常驻 Loop。
  void _playStateClips(String state) {
    final AnimationPlayer? player = _animPlayer;
    if (player == null) return;
    player.instances.clear();
    _activeClip = _bindings.entranceClip(state);
    if (_activeClip != null) {
      player.play(_activeClip!);
      appLog('[AMPHOREUS] anim-enter=$state clip=$_activeClip '
          'via=${_bindings.isMeasured(_activeClip!) ? 'paths' : 'name'}');
    } else {
      _alphaOverlay = const <String, double>{};
      appLog('[AMPHOREUS] anim-enter=$state clip=- (无绑定)');
    }
    // 常驻循环层：官方 clip 的 m_WrapMode=Loop（呼吸光/闪烁装饰）进态即开播。
    // 以 clip 自身的 `loop`（官方 `m_WrapMode=Loop` 派生）为准，名字含 Loop 只作兜底。
    final List<String> loops = <String>[
      for (final String name in _bindings.stateClips[state] ?? const <String>[])
        if (name != _activeClip &&
            ((player.clips[name]?.loop ?? false) || name.contains('Loop')))
          name,
    ];
    _loopClips = loops.toSet();
    for (final String name in loops) {
      player.play(name);
    }
    if (loops.isNotEmpty) {
      appLog('[AMPHOREUS] anim-loop=$state clips=${loops.join(",")}');
    }
  }

  /// 加载动画 clip JSON。
  Future<Map<String, AnimClip>> _loadClips() async {
    return AnimationPlayer.loadAllClips();
  }

  /// 材质注册表（名字 → 参数），从 `app/data/materials.json` 装入。
  ///
  /// **加载失败时留空表**，`NodePainter` 会回退到普通图片绘制——
  /// 不猜材质，也不因为材质缺失就少画节点。
  Map<String, MaterialParams> _materials = const <String, MaterialParams>{};

  /// 材质动画时间（秒）。由 `_animTimer` 的 16ms tick 累加，
  /// **不用 `DateTime.now()`**——冻结模式（`freeze=1`）下必须停在 0，
  /// 否则 `gate_pixel` 的逐像素重渲染会随墙上时间漂移。
  double _materialSeconds = 0;

  Future<void> _loadMaterials() async {
    try {
      final String raw = await rootBundle.loadString('app/data/materials.json');
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      final Map<String, MaterialParams> out = <String, MaterialParams>{};
      for (final dynamic e in list) {
        if (e is! Map<String, Object?>) continue;
        final MaterialParams m = MaterialParams.fromJson(e);
        if (m.name.isNotEmpty) out[m.name] = m;
      }
      if (mounted) setState(() => _materials = out);
    } catch (_) {
      // 空表即是降级：painter 的 `materials.containsKey` 一律 false。
      if (mounted) setState(() => _materials = const <String, MaterialParams>{});
    }
  }

  /// 加载应用内「关于」页数据（`app/data/about.json`）。
  Future<void> _loadAbout() async {
    try {
      final String raw = await rootBundle.loadString('app/data/about.json');
      final Map<String, dynamic> data =
          jsonDecode(raw) as Map<String, dynamic>;
      if (mounted) {
        setState(() => _aboutData = data);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _aboutData = <String, dynamic>{
              'title': 'Amphoreus',
              'facts': <String>['关于页数据不可用：$e'],
            });
      }
    }
  }

  Future<void> _load(String id, {bool pushHistory = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // 记录导航历史（用于"返回"功能）
    if (pushHistory) {
      _navHistory.add(_state);
      // 限制历史长度（最多保留 20 条）
      if (_navHistory.length > 20) {
        _navHistory.removeAt(0);
      }
    }

    try {
      // 预加载 SDF 图集（一次性，跨状态共享）
      final Map<String, ui.Image> sdfAtlases = await SdfAtlasLoader.loadAll();
      if (!mounted) return;

      // 预加载 SDF 字符位置映射（一次性，跨状态共享）
      final Map<String, dynamic> charPositions = await _loadSdfCharMapping();

      // 预加载 Spine 骨骼数据（一次性，跨状态共享）
      final Map<String, dynamic> spineData = await _loadSpine();

      // 预加载动画 clip（一次性，跨状态共享）
      final Map<String, AnimClip> clips = await _loadClips();
      // 官方 clip → 状态/节点绑定（tool/gen_anim_bindings.py 生成）
      final AnimBindings bindings = await AnimBindings.load();

      final String raw = await rootBundle.loadString(stateAssetPath(id));
      final Map<String, dynamic> json =
          jsonDecode(raw) as Map<String, dynamic>;
      final Object? rawCanvas = json['canvas'];
      final CanvasComp canvasCfg = rawCanvas is Map<String, Object?>
          ? CanvasComp.fromJson(rawCanvas)
          : CanvasComp.fallback;
      final List<dynamic> rawNodes =
          (json['nodes'] as List<dynamic>?) ?? const <dynamic>[];
      final List<Node> parsed = <Node>[
        for (final dynamic entry in rawNodes)
          if (entry is Map<String, dynamic>) Node.fromJson(entry),
      ];
      parsed.sort((Node a, Node b) => a.order.compareTo(b.order));
      // `order` 已经是官方 hierarchy 的深度优先遍历序（`mail` 是 0..117 连续唯一），
      // 它就是 UGUI 的绘制顺序。此前叠了 `(layer, depth, order)` 两级键：
      //   * `layer` 是 `GameObject.layer`（相机剔除位掩码），与渲染顺序无关，
      //     却把 `PictureBg`(layer=4) 排到 `Frame`(layer=2) 之后，整块不透明
      //     背景把边框、`Gra` 渐变全盖掉；
      //   * `depth` 先行等于广度优先，同样打乱 DFS 序（depth=5 的背景会盖住
      //     depth=4 的前景子节点）。
      // 只按 `order` 排序即与官方一致。
      final Map<String, ui.Image> images = await _loadImages(parsed);
      if (!mounted) return;
      if (!mounted) return;
      setState(() => _canvasCfg = canvasCfg);
      appLog('[AMPHOREUS] loaded=$id nodes=${parsed.length} tex=${images.length} spine=${spineData['skeletons'].length ?? 0} clips=${clips.length}');
      setState(() {
        _state = id;
        _nodes = parsed;
        _images = images;
        _sdfAtlases = sdfAtlases;
        _sdfCharPositions = charPositions;
        _bindings = bindings;
        _animPlayer = clips.isEmpty ? null : AnimationPlayer(clips: clips);
        // 初始化翻书控制器（bookletCover/bookletPage）
        _pageFlipController = (id == 'bookletCover' || id == 'bookletPage')
            ? PageFlipController(duration: 600, direction: FlipDirection.leftToRight)
            : null;
        // 初始化星图收集器（star 状态）
        _starCollector = id == 'star' ? StarCollector(
          stars: parsed.where((n) => n.cls.contains('star') || n.path.contains('star')).map((n) {
            return StarData(
              id: n.id,
              pathId: n.abs.l.toInt(), // 用 abs.l 作为简易 pathId
              position: [n.abs.l, n.abs.t],
              collected: false, // 默认未收集，实际应从存档恢复
              spriteName: n.img?.sprite ?? '',
            );
          }).toList(),
        ) : null;
        // 恢复存档数据（如果有）
        if (_savedArchive != null && _starCollector != null) {
          final StarCollector? restored = EventHandler.deserializeArchive(_savedArchive!);
          if (restored != null) {
            // 在现有 Collector 上应用存档恢复
            try {
              _starCollector!.deserialize(_savedArchive!);
              appLog('[AMPHOREUS] Archive restored: ${_starCollector!.collectedCount}/${_starCollector!.totalCount}');
            } catch (e) {
              appLog('[AMPHOREUS] Archive restore failed: $e');
            }
          }
        }
        _loading = false;
      });
      // 启动动画定时器并起播本态的官方 clip（冻结模式下只留静态姿态）
      if (_animPlayer != null && !_frozen) {
        _playStateClips(id);
        _startAnimTimer();
      } else if (_frozen) {
        appLog('[AMPHOREUS] anim-frozen state=$id');
      }
    } catch (e) {
      if (!mounted) return;
      appLog('[AMPHOREUS] load-fail=$id err=$e');
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  /// 加载 SDF 字符位置映射文件。
  Future<Map<String, dynamic>> _loadSdfCharMapping() async {
    try {
      final String raw = await rootBundle.loadString('fonts/sdf_char_mapping.json');
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      appLog('[AMPHOREUS] SDF char mapping load failed: $e');
      return const <String, dynamic>{};
    }
  }

  /// 加载 Spine 骨骼动画数据。
  Future<Map<String, dynamic>> _loadSpine() async {
    return SpineLoader.loadRawData();
  }

  /// 预加载本态引用的所有贴图；缺失的静默跳过（painter 会画色块）。
  Future<Map<String, ui.Image>> _loadImages(List<Node> nodes) async {
    final Set<String> files = <String>{
      for (final Node n in nodes)
        if (n.img != null && n.img!.resolved && n.img!.file.isNotEmpty) n.img!.file,
    };
    final Map<String, ui.Image> out = <String, ui.Image>{};
    final List<String> missing = <String>[];
    for (final String file in files) {
      try {
        // pubspec 声明的是 `sprites/` 目录，资源键是 `sprites/<basename>`。
        //
        // `img.file` 现在**带** `sprites/` 前缀（`sprites/xxx.png`），所以原来的
        // 写法 `rootBundle.load('sprites/$file')` 会拼成
        // `sprites/sprites/xxx.png`——**主路径永远抛异常**，每次都靠 `catch`
        // 里的裸 `file` 兜底救回来。功能没坏，但每张图都先踩一次异常，
        // 既是无谓开销，也掩盖了「两处路径约定不一致」这件事。
        //
        // 改成前缀感知：带前缀就直接用，不带就补上。
        final String key = file.startsWith('sprites/') ? file : 'sprites/$file';
        final ByteData data = await rootBundle.load(key);
        final ui.Codec codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
        );
        final ui.FrameInfo frame = await codec.getNextFrame();
        out[file] = frame.image;
        appLog('[AMPHOREUS] tex-ok=$file ${frame.image.width}x${frame.image.height}');
      } catch (e) {
        appLog('[AMPHOREUS] tex-miss=$file $e');
        // 素材未就位 → 记进致命错误清单（R-AMP-04），UI 会整屏阻断。
        // 不许「跳过 + 用颜色块兜底」：那样缺图与「本来无 sprite」在画面上
        // 长得一模一样，素材缺失就永远没人发现。
        missing.add(file);
      }
    }
    _missingAssets = List<String>.unmodifiable(missing);
    return out;
  }

  /// R-AMP-04 的阻断层：有贴图加载失败时整屏报错，不许静默降级。
  ///
  /// 手册 A-6 要的是「立即阻断」。这里给一个可读的错误页：列出每个缺失的
  /// `img.file`，并说明它跟「本来没有 sprite」的区别——后者是 Unity 的
  /// 白纹理语义，画着色矩形是对的，不该混进来。
  Widget _assetErrorPage(List<String> missing) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A0E0E),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '素材缺失，渲染已阻断',
                  style: TextStyle(
                    color: Color(0xFFFF6B6B),
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '手册 R-AMP-04 / §6.11（A-6）：贴图 404 必须立即阻断，'
                  '不许降级成占位图。当前态 ${missing.length} 张贴图读不到：',
                  style: const TextStyle(color: Color(0xFFE0D6D6), fontSize: 15),
                ),
                const SizedBox(height: 16),
                for (final String f in missing.take(20))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '· $f',
                      style: const TextStyle(
                        color: Color(0xFFFFB4B4),
                        fontSize: 13,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                if (missing.length > 20)
                  Text('…还有 ${missing.length - 20} 个',
                      style: const TextStyle(color: Color(0xFFE0D6D6))),
                const SizedBox(height: 20),
                const Text(
                  '修复：跑 `dart run tool/sync_runtime_assets.dart` 同步素材，'
                  '或 `dart run tool/gate_assets.dart` 定位引用闭包里的缺口。',
                  style: TextStyle(color: Color(0xFF9A9AA8), fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 应用内「关于」页：六项事实 + 许可声明 + 指向 THIRD-PARTY.md。
  /// 与 README.md / THIRD-PARTY.md 逐字一致（R-AMP-13 三处声明）。
  Widget _aboutPage() {
    final Map<String, dynamic>? data = _aboutData;
    if (data == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF11111A),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final List<String> facts =
        (data['facts'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<String>()
            .toList();
    // R-AMP-22：`design` 档的世界模拟数据必须在界面明示「本作设计」，
    // 不许把本作自创数值冒充官方数据。与 R-AMP-13 的六项事实分开呈现——
    // 六项事实是三处声明必须逐字一致的法律性声明，这一条是数据出处说明。
    final String designNote = (data['designNote'] as String? ?? '').trim();
    final List<dynamic> licenses =
        (data['licenses'] as List<dynamic>? ?? const <dynamic>[]);
    return Scaffold(
      backgroundColor: const Color(0xFF11111A),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  (data['title'] as String?) ?? 'Amphoreus',
                  style: const TextStyle(
                    color: Color(0xFFE8E2D4),
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  (data['subtitle'] as String?) ?? '',
                  style: const TextStyle(color: Color(0xFF9A937F), fontSize: 16),
                ),
                const SizedBox(height: 28),
                const Text(
                  '声明',
                  style: TextStyle(
                    color: Color(0xFFE8E2D4),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                if (designNote.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('ⓘ ',
                            style: TextStyle(color: Color(0xFF6FA8C8), fontSize: 15)),
                        Expanded(
                          child: Text(designNote,
                              style: const TextStyle(
                                color: Color(0xFF8FA8B8),
                                fontSize: 14,
                                height: 1.5,
                              )),
                        ),
                      ],
                    ),
                  ),
                for (final String fact in facts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('· ',
                            style: TextStyle(color: Color(0xFF9A937F), fontSize: 15)),
                        Expanded(
                          child: Text(fact,
                              style: const TextStyle(
                                  color: Color(0xFFCFC8B6), fontSize: 15, height: 1.6)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 28),
                const Text(
                  '许可声明',
                  style: TextStyle(
                    color: Color(0xFFE8E2D4),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                for (final dynamic row in licenses)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 260,
                          child: Text(
                            ((row as Map<String, dynamic>)['layer'] as String?) ?? '',
                            style: const TextStyle(
                                color: Color(0xFFCFC8B6), fontSize: 14),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${row['license'] ?? ''}（${row['file'] ?? ''}）',
                            style: const TextStyle(
                                color: Color(0xFF9A937F), fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),
                Text(
                  '完整声明见 ${(data['noticeLink'] as String?) ?? 'THIRD-PARTY.md'}',
                  style: const TextStyle(color: Color(0xFF7F7A6B), fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showAbout) {
      return _aboutPage();
    }
    if (_missingAssets.isNotEmpty) {
      return _assetErrorPage(_missingAssets);
    }
    return Scaffold(
      backgroundColor: const Color(0xFF11111A),
      body: Stack(
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              if (c.maxWidth <= 0 || c.maxHeight <= 0) {
                return const SizedBox.shrink();
              }
              // 用当前态的 CanvasScaler 配置，而不是硬编码常量。
              final double scale = _canvasCfg.scaleFor(c.maxWidth, c.maxHeight);
              return Center(
                child: Transform.scale(
                  scale: scale,
                  child: SizedBox(
                    width: _canvasCfg.refW,
                    height: _canvasCfg.refH,
                    child: _canvas(),
                  ),
                ),
              );
            },
          ),
          Positioned(left: 8, bottom: 8, child: _stateBar()),
          // 调试覆盖层（按 'H' 切换）
          if (_showDebugOverlay)
            Positioned(
              top: 8,
              left: 8,
              child: DebugOverlay(
                fps: _currentFps,
                nodeCount: _nodes.length,
                visibleCount: _nodes.where((n) => n.isVisible).length,
                currentState: _state,
                frameTimeMs: 16.0,
              ),
            ),
        ],
      ),
    );
  }

  Widget _canvas() {
    if (_error != null) {
      return ColoredBox(
        color: const Color(0xFF1A1020),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '状态加载失败：$_error',
                style: const TextStyle(color: Color(0xFFFF8080), fontSize: 20),
              ),
              const SizedBox(height: 16),
              // 错误恢复按钮组
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // 返回上一状态（如果有历史）
                  if (_navHistory.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: GestureDetector(
                        onTap: () => _loadBack(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3A5F8A),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '返回',
                            style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 14),
                          ),
                        ),
                      ),
                    ),
                  // 重载当前状态
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GestureDetector(
                      onTap: () => _load(_state, pushHistory: false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8A3B3B),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          '重载',
                          style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    if (_loading) {
      return const ColoredBox(
        color: Color(0xFF0B0B12),
        child: Center(
          child: Text(
            '加载中…',
            style: TextStyle(color: Color(0xFFB9C4DA), fontSize: 22),
          ),
        ),
      );
    }

    // 计算布局（LayoutGroup / ContentSizeFitter / AspectRatioFitter）
    final List<Box> layoutBoxes = LayoutCalculator.calculateAllLayouts(_nodes);

    // 每帧 tick（FPS 追踪 + 动画系统）
    _tickFrame();

    // 翻书动画：在 bookletCover ↔ bookletPage 切换时渲染
    final PageFlipData? flipFrame = _pageFlipController?.update();

    // 星图收集：在 star 状态下处理点击交互
    final bool isStarState = _state == 'star';

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (KeyEvent e) {
        if (e is KeyDownEvent) {
          // ESC 键：返回上一状态
          if (e.logicalKey == LogicalKeyboardKey.escape) {
            _handleEsc();
          }
          // 数字键 0-9：快速状态切换（对应 stateIds[0..9]）
          else if (e.character != null && e.character!.length == 1) {
            final int digit = int.tryParse(e.character!) ?? -1;
            if (digit >= 0 && digit < stateIds.length) {
              final EventHandlerResult result = EventHandler.handleQuickSwitch(digit);
              if (result.nextState != null && stateIds.contains(result.nextState!)) {
                appLog('[AMPHOREUS] Quick switch: $digit -> ${result.nextState}');
                _load(result.nextState!);
              }
            }
          }
          // 按 'H' 键切换调试覆盖层
          else if (e.character == 'h') {
            setState(() => _showDebugOverlay = !_showDebugOverlay);
          }
        }
      },
      child: GestureDetector(
        onTapDown: (TapDownDetails d) {
          // 翻书动画：点击触发翻页
          if (flipFrame != null && flipFrame.progress < 1.0) {
            appLog('[AMPHOREUS] Page flip in progress: ${flipFrame.progress.toStringAsFixed(2)}');
            return;
          }
          // 星图状态：处理星星收集点击
          if (isStarState && _starCollector != null) {
            _handleStarTap(d.localPosition);
          } else {
            _handleTap(d.localPosition);
          }
        },
        onDoubleTap: () => _handleDoubleTap(),
        child: ColoredBox(
          color: const Color(0xFF0B0B12),
          child: Stack(
            children: <Widget>[
              CustomPaint(
                painter: NodePainter(
                  nodes: _nodes,
                  imageCache: _images,
                  sdfAtlases: _sdfAtlases,
                  sdfCharPositions: _sdfCharPositions,
                  layoutBoxes: layoutBoxes,
                  debugBoxes: _debugBoxes,
                  wireframe: _wireframe,
                  showRoot: _showRoot,
                  alphaOverlay: _alphaOverlay,
                  materials: _materials,
                  timeSeconds: _materialSeconds,
                ),
                child: SizedBox.expand(),
              ),
              // 翻书动画覆盖层（当有翻页动画时显示）
              if (flipFrame != null)
                CustomPaint(
                  size: Size(_canvasCfg.refW, _canvasCfg.refH),
                  painter: _PageFlipPainter(flipFrame: flipFrame),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 返回上一状态（基于导航历史）。
  void _loadBack() {
    if (_navHistory.isEmpty) {
      appLog('[AMPHOREUS] Back: no history');
      return;
    }
    final String previous = _navHistory.removeLast();
    appLog('[AMPHOREUS] Back: $_state -> $previous');
    _load(previous, pushHistory: false); // 不重复记录历史
  }

  /// 处理星图状态下的点击：收集星星。
  void _handleStarTap(Offset localPos) {
    if (_starCollector == null) return;

    // 从后往前遍历（顶层节点优先）
    for (int i = _nodes.length - 1; i >= 0; i--) {
      final Node n = _nodes[i];
      if (!n.hit || !n.active || !n.selfActive || n.alpha <= 0.004) continue;
      final Box abs = n.abs;
      if (localPos.dx >= abs.l && localPos.dx <= abs.right &&
          localPos.dy >= abs.t && localPos.dy <= abs.bottom) {
        // 尝试收集这颗星星
        try {
          final bool collected = _starCollector!.collectStar(n.id);
          if (collected) {
            appLog('[AMPHOREUS] Star collected: ${n.id} (${_starCollector!.collectedCount}/${_starCollector!.totalCount})');
            // 收集完成后检查是否全部完成
            if (_starCollector!.isComplete) {
              appLog('[AMPHOREUS] All stars collected!');
            }
          } else {
            appLog('[AMPHOREUS] Star already collected: ${n.id}');
          }
        } catch (e) {
          appLog('[AMPHOREUS] Star tap failed: $e');
        }
        return; // 只处理最顶层 hit 节点
      }
    }
  }

  /// 处理点击事件：找到 hit=true 的节点中覆盖点击位置的第一个，触发对应转换。
  void _handleTap(Offset localPos) {
    // 从后往前遍历（顶层节点优先）
    for (int i = _nodes.length - 1; i >= 0; i--) {
      final Node n = _nodes[i];
      if (!n.hit || !n.active || !n.selfActive || n.alpha <= 0.004) continue;
      final Box abs = n.abs;
      if (localPos.dx >= abs.l && localPos.dx <= abs.right &&
          localPos.dy >= abs.t && localPos.dy <= abs.bottom) {
        // 使用 EventHandler 处理点击（统一事件分发，返回转换结果）
        final String eventType = _eventTypeForCls(n.cls);
        final EventHandlerResult result = EventHandler.handle(n, eventType);

        // 如果 EventHandler 返回了目标状态，执行转换
        if (result.nextState != null && stateIds.contains(result.nextState!)) {
          appLog('[AMPHOREUS] Tap: ${n.id} (${n.cls}) -> ${result.nextState}');
          _load(result.nextState!);
        } else {
          appLog('[AMPHOREUS] Tap on ${n.cls}: no transition for $eventType');
        }
        return; // 只处理最顶层 hit 节点
      }
    }
  }

  /// 根据节点 cls 推断点击事件类型。
  ///
  /// 事件名对齐手册 §6.2 / `attic/js-2026-11/js/fsm.js` 的权威边集：
  /// catalog 下 Wiki 按钮是 `click:term`（Lua binder BtnWiki→btn_wiki），
  /// Mimi 按钮是 `click:mimi`（BtnMem→btn_mem），不是 click:wiki/click:talk。
  String _eventTypeForCls(String cls) {
    if (cls.contains('wiki') || cls.contains('term')) return 'click:term';
    if (cls.contains('mimi') || cls.contains('mem') || cls.contains('talk')) {
      return 'click:mimi';
    }
    if (cls.contains('book')) return 'click:book';
    if (cls.contains('item') || cls.contains('icon')) return 'click:item';
    if (cls.contains('star')) return 'click:star';
    if (cls.contains('mail')) return 'click:mail';
    if (cls.contains('reward')) return 'click:reward';
    if (cls.contains('page') || cls.contains('bg')) return 'click:cover';
    if (cls.contains('cover') || cls.contains('deco')) return 'click:cover';
    if (cls.contains('error') || cls.contains('err')) return 'error';
    if (cls.contains('retry') || cls.contains('close')) return 'retry';
    if (cls.contains('back')) return 'esc';
    // 默认：catalog 状态下的点击
    return 'click:item';
  }

  /// 处理双击事件。
  void _handleDoubleTap() {
    // 使用 EventHandler.handleDoubleTap（统一事件分发）
    if (_nodes.isNotEmpty) {
      // 找到最顶层的 hit=true 节点（如果有）
      for (int i = _nodes.length - 1; i >= 0; i--) {
        final Node n = _nodes[i];
        if (n.hit && n.active && n.selfActive && n.alpha > 0.004) {
          EventHandler.handleDoubleTap(n);
          break; // 只处理最顶层 hit 节点
        }
      }
    }
    // 在 catalog 状态下，双击可能触发特殊行为（如快速翻书）
    if (_state == 'catalog') {
      appLog('[AMPHOREUS] Double-tap on catalog: no action defined');
    } else if (_state == 'bookletPage') {
      // 双击翻到下一页（如果有）
      appLog('[AMPHOREUS] Double-tap on bookletPage: advance');
    }
  }

  /// 处理 ESC 键：按 FSM 规则返回上一状态。
  void _handleEsc() {
    // 使用 EventHandler.handleEsc（统一事件分发，返回转换结果）
    if (_nodes.isNotEmpty) {
      // 找到最顶层的 hit=true 节点（如果有）
      Node? topHitNode;
      for (int i = _nodes.length - 1; i >= 0; i--) {
        final Node n = _nodes[i];
        if (n.hit && n.active && n.selfActive && n.alpha > 0.004) {
          topHitNode = n;
          break;
        }
      }
      if (topHitNode != null) {
        final EventHandlerResult result = EventHandler.handleEsc(topHitNode);

        // 如果 EventHandler 返回了目标状态，执行转换
        if (result.nextState != null && stateIds.contains(result.nextState!)) {
          appLog('[AMPHOREUS] ESC: $_state -> ${result.nextState}');
          _load(result.nextState!);
        } else {
          // 没有节点级别的转换，使用导航历史回退
          _loadBack();
        }
      } else {
        // 没有 hit 节点，使用导航历史回退
        _loadBack();
      }
    } else {
      // 没有节点，使用导航历史回退
      _loadBack();
    }
  }

  /// 保存当前星图收集进度到存档。
  void _saveArchive() {
    if (_starCollector == null) {
      appLog('[AMPHOREUS] Save archive: no collector in current state');
      return;
    }
    final String? archive = EventHandler.serializeArchive(_starCollector!);
    if (archive != null) {
      setState(() => _savedArchive = archive);
      appLog('[AMPHOREUS] Archive saved: ${_starCollector!.collectedCount}/${_starCollector!.totalCount}');
    }
  }

  Widget _stateBar() {
    // 计算调试信息。
    final int activeNodes = _nodes.where((n) => n.active && n.selfActive).length;
    final Set<int> layers = _nodes.map((n) => n.layer).toSet();
    final int placeholderCount = _nodes.where((n) {
      if (n.img == null) return false;
      return n.img!.isPlaceholder;
    }).length;
    final double placeholderRatio = _nodes.isEmpty ? 0.0 : placeholderCount / _nodes.length;

    // 节点类型统计
    int txtCount = 0, imgCount = 0, spineCount = 0, maskCount = 0, unkCount = 0;
    for (final Node n in _nodes) {
      if (!n.active || !n.selfActive) continue;
      final bool isText = n.text != null && n.text!.hasContent;
      final bool isImg = n.img != null && !n.img!.isPlaceholder;
      if (isText) {
        txtCount++;
      } else if (isImg) {
        spineCount += n.img!.file.endsWith('.json') ? 1 : 0;
        imgCount += n.img!.file.endsWith('.json') ? 0 : 1;
      } else {
        maskCount += n.mask != null ? 1 : 0;
        unkCount++;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCC101018),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // 状态名（当前高亮）
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF3A5F8A),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _state,
              style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 12),
            ),
          ),
          const SizedBox(width: 6),
          // 状态切换按钮（非当前状态的）
          for (final String id in stateIds)
            if (id != _state)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: GestureDetector(
                  onTap: () => _load(id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0x22FFFFFF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      id,
                      style: const TextStyle(color: Color(0xFFB9C4DA), fontSize: 12),
                    ),
                  ),
                ),
              ),
          const SizedBox(width: 6),
          // 重载按钮
          GestureDetector(
            onTap: () => _load(_state, pushHistory: false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '重载',
                style: TextStyle(color: Color(0xFFB9C4DA), fontSize: 12),
              ),
            ),
          ),
          // 返回按钮（有历史时显示）
          if (_navHistory.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: GestureDetector(
                onTap: () => _loadBack(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0x22FFFFFF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '返回',
                    style: TextStyle(color: Color(0xFFB9C4DA), fontSize: 12),
                  ),
                ),
              ),
            ),
          // 存档按钮（仅在 star 状态显示）
          if (_state == 'star' && _starCollector != null) ...<Widget>[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: () => _saveArchive(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x22FFFFFF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '存档',
                  style: TextStyle(color: Color(0xFFB9C4DA), fontSize: 12),
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),
          // Wireframe 开关
          GestureDetector(
            onTap: () => setState(() => _wireframe = !_wireframe),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _wireframe
                    ? const Color(0xFF2F6E4A)
                    : const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '结构',
                style: TextStyle(
                  color: _wireframe
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFFB9C4DA),
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Root 开关（显示/隐藏满屏根节点 wireframe）
          GestureDetector(
            onTap: () => setState(() => _showRoot = !_showRoot),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _showRoot
                    ? const Color(0xFF6E4A2F)
                    : const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Root',
                style: TextStyle(
                  color: _showRoot
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFFB9C4DA),
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // AABB 开关
          GestureDetector(
            onTap: () => setState(() => _debugBoxes = !_debugBoxes),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _debugBoxes
                    ? const Color(0xFF8A3B3B)
                    : const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'AABB',
                style: TextStyle(
                  color: _debugBoxes
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFFB9C4DA),
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 调试信息：状态名、活跃节点/总节点、层级数、占位贴图比例
          // 新增：节点类型统计 (txt/img/spine/mask/unk)
          Text(
            '$_state  $activeNodes/${_nodes.length}L$layers.length'
            '${placeholderRatio > 0 ? ' ph=$placeholderCount' : ''}'
            ' [t$txtCount i$imgCount s$spineCount m$maskCount u$unkCount]',
            style: const TextStyle(color: Color(0xFF7F8AA3), fontSize: 11),
          ),
        ],
      ),
    );
  }
}
/// 翻书动画绘制器（用于 PageFlipController 的可视化）。
class _PageFlipPainter extends CustomPainter {
  _PageFlipPainter({required this.flipFrame});

  final PageFlipData flipFrame;

  @override
  void paint(Canvas canvas, Size size) {
    // 根据翻书进度绘制翻页效果
    final double progress = flipFrame.progress;
    final double angle = flipFrame.angle;

    // 创建变换矩阵（旋转 + 缩放）
    final Matrix4 transform = Matrix4.identity()
      // ignore: deprecated_member_use
      ..translate(size.width * 0.5 + flipFrame.offsetX)
      // ignore: deprecated_member_use
      ..translate(0, size.height * 0.5 + flipFrame.offsetY)
      ..rotateZ(angle * math.pi / 180)
      // ignore: deprecated_member_use
      ..scale(flipFrame.scaleX, flipFrame.scaleY)
      // ignore: deprecated_member_use
      ..translate(-size.width * 0.5, -size.height * 0.5);

    // 绘制半透明翻页层（模拟纸张效果）
    final Paint pagePaint = Paint()
      ..color = Color.lerp(
        const Color(0xFF1A1020),
        const Color(0x80B9C4DA),
        progress,
      ) ?? const Color(0xFF1A1020)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.transform(transform.storage);
    canvas.drawRect(Offset.zero & size, pagePaint);

    // 绘制翻页边缘高光
    final Paint edgePaint = Paint()
      ..color = const Color(0x40FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawRect(Offset.zero & size, edgePaint);
    canvas.restore();

    // 绘制进度指示器（底部小条）
    final Rect progressRect = Rect.fromLTWH(0, size.height - 4, size.width * progress, 4);
    final Paint progressPaint = Paint()
      ..color = const Color(0xFF3A5F8A)
      ..style = PaintingStyle.fill;
    canvas.drawRect(progressRect, progressPaint);
  }

  @override
  bool shouldRepaint(covariant _PageFlipPainter oldDelegate) {
    return flipFrame.progress != oldDelegate.flipFrame.progress;
  }
}
