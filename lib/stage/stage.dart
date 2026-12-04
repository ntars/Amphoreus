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
  Map<String, ui.Image> _images = const <String, ui.Image>{};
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

  @override
  void initState() {
    super.initState();
    // URL fragment 直接指定状态：`#star` / `#catalog` …，便于分享与截图。
    final String frag = Uri.base.fragment;
    if (stateIds.contains(frag)) _state = frag;
    _frozen = Uri.base.queryParameters['freeze'] == '1';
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
      final AnimationPlayer? player = _animPlayer;
      if (player == null) return;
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
      final Map<String, double> next = _overlayFrom(inst);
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
    if (values.isEmpty) return _alphaOverlay;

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
      debugPrint('[AMPHOREUS] anim-enter=$state clip=$_activeClip '
          'via=${_bindings.isMeasured(_activeClip!) ? 'paths' : 'name'}');
    } else {
      _alphaOverlay = const <String, double>{};
      debugPrint('[AMPHOREUS] anim-enter=$state clip=- (无绑定)');
    }
  }

  /// 加载动画 clip JSON。
  Future<Map<String, AnimClip>> _loadClips() async {
    return AnimationPlayer.loadAllClips();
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
      final List<dynamic> rawNodes =
          (json['nodes'] as List<dynamic>?) ?? const <dynamic>[];
      final List<Node> parsed = <Node>[
        for (final dynamic entry in rawNodes)
          if (entry is Map<String, dynamic>) Node.fromJson(entry),
      ];
      parsed.sort((Node a, Node b) {
        if (a.layer != b.layer) return a.layer.compareTo(b.layer);
        if (a.depth != b.depth) return a.depth.compareTo(b.depth);
        return a.order.compareTo(b.order);
      });
      final Map<String, ui.Image> images = await _loadImages(parsed);
      if (!mounted) return;
      debugPrint('[AMPHOREUS] loaded=$id nodes=${parsed.length} tex=${images.length} spine=${spineData['skeletons'].length ?? 0} clips=${clips.length}');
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
              debugPrint('[AMPHOREUS] Archive restored: ${_starCollector!.collectedCount}/${_starCollector!.totalCount}');
            } catch (e) {
              debugPrint('[AMPHOREUS] Archive restore failed: $e');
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
        debugPrint('[AMPHOREUS] anim-frozen state=$id');
      }
    } catch (e) {
      if (!mounted) return;
      debugPrint('[AMPHOREUS] load-fail=$id err=$e');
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
      debugPrint('[AMPHOREUS] SDF char mapping load failed: $e');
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
    for (final String file in files) {
      try {
        // pubspec 声明的是 `sprites/` 目录，因此资源键是 `sprites/<file>`；
        // 裸文件名只在旧布局下成立，留作兜底。
        ByteData data;
        try {
          data = await rootBundle.load('sprites/$file');
        } on Object {
          data = await rootBundle.load(file);
        }
        final ui.Codec codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
        );
        final ui.FrameInfo frame = await codec.getNextFrame();
        out[file] = frame.image;
        debugPrint('[AMPHOREUS] tex-ok=$file ${frame.image.width}x${frame.image.height}');
      } catch (e) {
        debugPrint('[AMPHOREUS] tex-miss=$file $e');
        // 素材未就位：跳过，painter 用颜色块兜底。
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF11111A),
      body: Stack(
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              if (c.maxWidth <= 0 || c.maxHeight <= 0) {
                return const SizedBox.shrink();
              }
              final double scale =
                  math.pow(c.maxWidth / Stage.refW, Stage.match).toDouble() *
                      math.pow(c.maxHeight / Stage.refH, Stage.match).toDouble();
              return Center(
                child: Transform.scale(
                  scale: scale,
                  child: SizedBox(
                    width: Stage.refW,
                    height: Stage.refH,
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
                debugPrint('[AMPHOREUS] Quick switch: $digit -> ${result.nextState}');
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
            debugPrint('[AMPHOREUS] Page flip in progress: ${flipFrame.progress.toStringAsFixed(2)}');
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
                ),
                child: SizedBox.expand(),
              ),
              // 翻书动画覆盖层（当有翻页动画时显示）
              if (flipFrame != null)
                CustomPaint(
                  size: const Size(Stage.refW, Stage.refH),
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
      debugPrint('[AMPHOREUS] Back: no history');
      return;
    }
    final String previous = _navHistory.removeLast();
    debugPrint('[AMPHOREUS] Back: $_state -> $previous');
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
            debugPrint('[AMPHOREUS] Star collected: ${n.id} (${_starCollector!.collectedCount}/${_starCollector!.totalCount})');
            // 收集完成后检查是否全部完成
            if (_starCollector!.isComplete) {
              debugPrint('[AMPHOREUS] All stars collected!');
            }
          } else {
            debugPrint('[AMPHOREUS] Star already collected: ${n.id}');
          }
        } catch (e) {
          debugPrint('[AMPHOREUS] Star tap failed: $e');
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
          debugPrint('[AMPHOREUS] Tap: ${n.id} (${n.cls}) -> ${result.nextState}');
          _load(result.nextState!);
        } else {
          debugPrint('[AMPHOREUS] Tap on ${n.cls}: no transition for $eventType');
        }
        return; // 只处理最顶层 hit 节点
      }
    }
  }

  /// 根据节点 cls 推断点击事件类型。
  String _eventTypeForCls(String cls) {
    if (cls.contains('book')) return 'click:book';
    if (cls.contains('item') || cls.contains('icon')) return 'click:item';
    if (cls.contains('star')) return 'click:star';
    if (cls.contains('wiki')) return 'click:wiki';
    if (cls.contains('mail')) return 'click:mail';
    if (cls.contains('reward')) return 'click:reward';
    if (cls.contains('talk')) return 'click:talk';
    if (cls.contains('page') || cls.contains('bg')) return 'click:page';
    if (cls.contains('cover') || cls.contains('deco')) return 'click:cover';
    if (cls.contains('back') || cls.contains('close')) return 'click:back';
    if (cls.contains('error') || cls.contains('err')) return 'click:error';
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
      debugPrint('[AMPHOREUS] Double-tap on catalog: no action defined');
    } else if (_state == 'bookletPage') {
      // 双击翻到下一页（如果有）
      debugPrint('[AMPHOREUS] Double-tap on bookletPage: advance');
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
          debugPrint('[AMPHOREUS] ESC: $_state -> ${result.nextState}');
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
      debugPrint('[AMPHOREUS] Save archive: no collector in current state');
      return;
    }
    final String? archive = EventHandler.serializeArchive(_starCollector!);
    if (archive != null) {
      setState(() => _savedArchive = archive);
      debugPrint('[AMPHOREUS] Archive saved: ${_starCollector!.collectedCount}/${_starCollector!.totalCount}');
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
