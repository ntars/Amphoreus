import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/node.dart';
import '../render/painter.dart';
import '../states/state_data.dart';

/// 1920×1080 固定舞台。
///
/// 缩放语义与 Unity `CanvasScaler` 的
/// `ScaleWithScreenSize + ScreenMatchMode.MatchWidthOrHeight(match = 0.5)` 一致：
/// `scale = sqrt(w / 1920) * sqrt(h / 1080)`（§2.5.1）。
class Stage extends StatefulWidget {
  const Stage({super.key});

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

  @override
  void initState() {
    super.initState();
    // URL fragment 直接指定状态：`#star` / `#catalog` …，便于分享与截图。
    final String frag = Uri.base.fragment;
    if (stateIds.contains(frag)) _state = frag;
    _load(_state);
  }

  Future<void> _load(String id) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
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
      debugPrint('[AMPHOREUS] loaded=$id nodes=${parsed.length} tex=${images.length}');
      setState(() {
        _state = id;
        _nodes = parsed;
        _images = images;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      debugPrint('[AMPHOREUS] load-fail=$id err=$e');
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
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
        final ByteData data = await rootBundle.load(file);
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
        ],
      ),
    );
  }

  Widget _canvas() {
    if (_error != null) {
      return ColoredBox(
        color: const Color(0xFF1A1020),
        child: Center(
          child: Text(
            '状态加载失败：$_error',
            style: const TextStyle(color: Color(0xFFFF8080), fontSize: 20),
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
    return ColoredBox(
      color: const Color(0xFF0B0B12),
      child: CustomPaint(
        painter: NodePainter(
          nodes: _nodes,
          imageCache: _images,
          debugBoxes: _debugBoxes,
          wireframe: _wireframe,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _stateBar() {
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
          for (final String id in stateIds)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: GestureDetector(
                onTap: () => _load(id),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: id == _state
                        ? const Color(0xFF4A6FA5)
                        : const Color(0x22FFFFFF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    id,
                    style: TextStyle(
                      color: id == _state
                          ? const Color(0xFFFFFFFF)
                          : const Color(0xFFB9C4DA),
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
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
          const SizedBox(width: 8),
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
          Text(
            'nodes=${_nodes.length} tex=${_images.length}',
            style: const TextStyle(color: Color(0xFF7F8AA3), fontSize: 11),
          ),
        ],
      ),
    );
  }
}