// player —— M2 动画层播放控制器（T-M1-04）。
//
// 从 `assets/data/anim/clips/*.json` 加载 clip，按时间轴插值求值，
// 并将结果应用到节点属性（position, alpha, color, scale）。

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'clip.dart';

/// 动画播放状态。
enum PlayState { stopped, playing, paused }

/// 一个 clip 的运行时实例。
class ClipInstance {
  ClipInstance({
    required this.clip,
    required this.playState,
  }) : _currentTime = 0.0;

  final AnimClip clip;
  PlayState playState;
  double _currentTime;

  /// 当前播放时间（秒）。
  double get currentTime => _currentTime;

  /// 设置播放时间。
  set currentTime(double value) {
    _currentTime = value.clamp(0.0, clip.duration);
  }

  /// 播放进度（0..1）。
  double get progress => clip.duration > 0 ? _currentTime / clip.duration : 1.0;

  /// 在指定时间求值，返回 path → value 映射。
  Map<String, double> evaluate() => clip.evaluateAt(_currentTime);

  /// 更新播放时间（步进 dt 秒）。
  void tick(double dt) {
    if (playState != PlayState.playing) return;
    _currentTime += dt;
    // 循环播放
    if (_currentTime >= clip.duration) {
      _currentTime = clip.loop ? 0.0 : clip.duration;
      if (!clip.loop) {
        playState = PlayState.stopped;
      }
    }
  }

  /// 重置到起始时间。
  void reset() {
    _currentTime = 0.0;
    playState = PlayState.stopped;
  }

  Map<String, dynamic> toJson() => {
        'clipName': clip.name,
        'playState': playState.toString(),
        'currentTime': _currentTime,
        'progress': progress,
      };
}

/// 动画播放控制器。
/// 官方 clip 目录（pubspec 必须声明该目录，见 gate_bundle）。
const String _clipDir = 'app/data/anim/clips';

class AnimationPlayer {
  AnimationPlayer({required this.clips});

  /// 所有已加载的 clip。
  final Map<String, AnimClip> clips;

  /// 当前活跃的播放实例（按 clip name 索引）。
  final Map<String, ClipInstance> instances = {};

  /// 加载所有 clip JSON。
  ///
  /// PWA 运行时没有 `dart:io`，所以优先走资源束：`_index.json` 提供 clip 名单，
  /// 逐个 `rootBundle.loadString('app/data/anim/clips/<name>.json')`。
  /// 只有在资源束不可用（纯 VM 单测）时才回退到目录遍历。
  static Future<Map<String, AnimClip>> loadAllClips() async {
    final Map<String, AnimClip> result = <String, AnimClip>{};

    for (final String name in await _clipNames()) {
      final AnimClip? clip = await _loadClipByName(name);
      if (clip != null) result[name] = clip;
    }

    debugPrint('[AMPHOREUS] 成功加载 ${result.length} 个 clip');
    return result;
  }

  /// clip 名单：来自资源束里的 `_index.json`（pubspec 声明了 clip 目录）。
  static Future<List<String>> _clipNames() async {
    try {
      final String raw = await rootBundle.loadString('$_clipDir/_index.json');
      final Map<String, dynamic> json =
          (JsonDecoder().convert(raw) as Map).cast<String, dynamic>();
      final List<dynamic> entries =
          (json['entries'] as List<dynamic>?) ?? const <dynamic>[];
      final List<String> names = <String>[
        for (final dynamic e in entries)
          if (e is Map<String, dynamic> && e['name'] is String) e['name'] as String,
      ];
      if (names.isNotEmpty) return names;
      debugPrint('[AMPHOREUS] clip 索引为空');
      return const <String>[];
    } catch (e) {
      debugPrint('[AMPHOREUS] 资源束无 clip 索引（pubspec 未声明 app/data/anim/clips/）：$e');
      return const <String>[];
    }
  }

  /// 单个 clip：全部走资源束（Web 与 VM 一致，不需要 dart:io）。
  static Future<AnimClip?> _loadClipByName(String name) async {
    String raw;
    try {
      raw = await rootBundle.loadString('$_clipDir/$name.json');
    } catch (e) {
      debugPrint('[AMPHOREUS] clip 缺失：$name — $e');
      return null;
    }
    try {
      final Map<String, dynamic> json =
          (JsonDecoder().convert(raw) as Map).cast<String, dynamic>();
      return AnimClip.fromJson(json);
    } catch (e) {
      debugPrint('[AMPHOREUS] Clip 解析失败：$name — $e');
      return null;
    }
  }

  /// 从 anim_clips.json 元数据加载（不加载完整曲线，仅统计）。
  static Future<Map<String, dynamic>> loadClipMetadata() async {
    try {
      final String raw = await rootBundle.loadString('app/data/anim_clips.json');
      return (jsonDecode(raw) as List<dynamic>)
          .map((dynamic e) => e as Map<String, dynamic>)
          .toList(growable: false) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[AMPHOREUS] anim_clips.json 元数据加载失败：$e');
      return const <String, dynamic>{};
    }
  }

  /// 获取所有 clip 的统计信息。
  static Future<Map<String, dynamic>> getClipStats() async {
    final Map<String, AnimClip> clips = await loadAllClips();
    return {
      'total': clips.length,
      'names': clips.keys.toList(),
    };
  }

  /// 创建或获取播放实例。
  ClipInstance getOrCreate(String clipName) {
    final AnimClip? clip = clips[clipName];
    if (clip == null) {
      debugPrint('[AMPHOREUS] Clip 不存在：$clipName');
      return ClipInstance(
        clip: const AnimClip(
          name: 'unknown',
          source: '',
          duration: 0,
          sampleRate: 1,
          loop: false,
          curves: [],
        ),
        playState: PlayState.stopped,
      );
    }

    if (!instances.containsKey(clipName)) {
      instances[clipName] = ClipInstance(
        clip: clip,
        playState: PlayState.stopped,
      );
    }

    return instances[clipName]!;
  }

  /// 播放指定 clip。
  void play(String clipName) {
    final ClipInstance instance = getOrCreate(clipName);
    if (instance.playState == PlayState.stopped) {
      instance.reset();
    }
    instance.playState = PlayState.playing;
  }

  /// 暂停指定 clip。
  void pause(String clipName) {
    final ClipInstance? instance = instances[clipName];
    if (instance != null) {
      instance.playState = PlayState.paused;
    }
  }

  /// 停止指定 clip。
  void stop(String clipName) {
    final ClipInstance? instance = instances[clipName];
    if (instance != null) {
      instance.reset();
    }
  }

  /// 更新所有播放中的 clip（步进 dt 秒）。
  void tick(double dt) {
    for (final String name in instances.keys) {
      final ClipInstance instance = instances[name]!;
      instance.tick(dt);
    }
  }

  /// 获取所有活跃的 clip name。
  Set<String> get activeClips => {
        for (final MapEntry<String, ClipInstance> e in instances.entries)
          if (e.value.playState == PlayState.playing) e.key,
      };

  /// 获取所有 clip 的统计信息。
  Map<String, dynamic> get stats => {
        'total': clips.length,
        'instances': instances.length,
        'active': activeClips.length,
      };

  @override
  String toString() => 'AnimationPlayer(clips=${clips.length}, instances=${instances.length})';
}
