/// save —— 存档序列化与校验（R-AMP-11 / 手册 §6.6）。
///
/// 专用格式，不兼容原作。存档是**不可变快照**：所有字段 final，没有 setter，
/// 满足 R-AMP-10「开始后不能改参数/种子」。
///
/// checksum = sha256(canonical(world + tick + seedHash))。
/// 存 seedHash 不只存 seed：防止改种子字符串忘改哈希（手册明确要求两者匹配）。
library;

import 'dart:convert';

import 'prng.dart';
import 'sha256.dart';
import 'world.dart';

const String saveFormat = 'amphoreus-save';
const int saveVersion = 1;

/// 不可变存档快照。
class SaveData {
  const SaveData({
    required this.createdAt,
    required this.seed,
    required this.seedHash,
    required this.params,
    required this.tick,
    required this.cycle,
    required this.blackTide,
    required this.entropy,
    required this.equation,
    required this.sparksTaken,
    required this.world,
    required this.checksum,
  });

  final String createdAt;
  final String seed;
  final String seedHash;
  final Map<String, dynamic> params;
  final int tick;
  final int cycle;
  final double blackTide;
  final double entropy;
  final double equation;
  final int sparksTaken;
  final Map<String, dynamic> world;
  final String checksum;

  /// 从世界状态生成存档。params 显式记录（世界规则/初始状态/难度）。
  factory SaveData.fromWorld(
    WorldState st, {
    required String seed,
    required String createdAt,
    Map<String, dynamic>? params,
  }) {
    final String hash = hashSeed(seed).toString();
    final Map<String, dynamic> world = <String, dynamic>{
      'cities': <Map<String, dynamic>>[
        for (final CityState c in st.cities.values)
          <String, dynamic>{
            'id': c.id, 'pop': c.pop, 'order_v': c.orderV, 'faith': c.faith,
            'tide': c.tide, 'fallen': c.fallen, 'mood': c.mood,
          },
      ],
      'titans': <Map<String, dynamic>>[
        for (final TitanState t in st.titans.values)
          <String, dynamic>{
            'id': t.id, 'taken': t.taken, 'imbalance': t.imbalance, 'mood': t.mood,
          },
      ],
      'scions': <Map<String, dynamic>>[
        for (final ScionState s in st.scions.values)
          <String, dynamic>{
            'id': s.id, 'state': s.state, 'progress': s.progress,
            'burden': s.burden, 'thought': s.thought, 'alive': s.alive,
          },
      ],
    };
    final Map<String, dynamic> core = <String, dynamic>{
      'world': world,
      'tick': st.tick,
      'seedHash': hash,
    };
    final String canonical = jsonEncode(core);
    return SaveData(
      createdAt: createdAt,
      seed: seed,
      seedHash: hash,
      params: params ?? <String, dynamic>{
        'worldRule': 'canon-v2',
        'initialState': 'echo-of-catastrophe',
        'difficulty': 'normal',
      },
      tick: st.tick,
      cycle: st.cycle,
      blackTide: st.blackTide,
      entropy: st.entropy,
      equation: st.equation,
      sparksTaken: st.sparksTaken,
      world: world,
      checksum: sha256Hex(utf8.encode(canonical)),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'format': saveFormat,
        'version': saveVersion,
        'createdAt': createdAt,
        'seed': seed,
        'seedHash': seedHash,
        'params': params,
        'tick': tick,
        'cycle': cycle,
        'blackTide': blackTide,
        'entropy': entropy,
        'equation': equation,
        'sparksTaken': sparksTaken,
        'world': world,
        'checksum': checksum,
      };

  /// JSON 字节串（往返一致判定用）。
  List<int> encode() => utf8.encode(jsonEncode(toJson()));

  /// 校验 checksum 与 seed/seedHash 匹配。返回错误说明，合法返回 null。
  String? validate() {
    if (seedHash != hashSeed(seed).toString()) return 'seed/seedHash 不匹配';
    final Map<String, dynamic> core = <String, dynamic>{
      'world': world,
      'tick': tick,
      'seedHash': seedHash,
    };
    final String expect = sha256Hex(utf8.encode(jsonEncode(core)));
    if (checksum != expect) return 'checksum 不匹配';
    return null;
  }

  /// 从存档恢复世界，供「中途继续」。
  WorldState restore() {
    final String? err = validate();
    if (err != null) throw FormatException('存档校验失败：$err');
    final WorldState st = WorldState.fresh(hashSeed(seed).toUnsigned(32).toInt(),
        tick: tick);
    st.cycle = cycle;
    st.blackTide = blackTide;
    st.entropy = entropy;
    st.equation = equation;
    st.sparksTaken = sparksTaken;
    final List<dynamic> cities = world['cities'] as List<dynamic>;
    for (final dynamic row in cities) {
      final Map<String, dynamic> r = row as Map<String, dynamic>;
      final CityState? c = st.cities[r['id'] as String];
      if (c == null) continue;
      c.pop = (r['pop'] as num).toInt();
      c.orderV = (r['order_v'] as num).toDouble();
      c.faith = (r['faith'] as num).toDouble();
      c.tide = (r['tide'] as num).toDouble();
      c.fallen = r['fallen'] == true;
      c.mood = (r['mood'] as String?) ?? c.mood;
    }
    for (final dynamic row in (world['titans'] as List<dynamic>)) {
      final Map<String, dynamic> r = row as Map<String, dynamic>;
      final TitanState? t = st.titans[r['id'] as String];
      if (t == null) continue;
      t.taken = r['taken'] == true;
      t.imbalance = (r['imbalance'] as num).toDouble();
      t.mood = (r['mood'] as String?) ?? t.mood;
    }
    for (final dynamic row in (world['scions'] as List<dynamic>)) {
      final Map<String, dynamic> r = row as Map<String, dynamic>;
      final ScionState? s = st.scions[r['id'] as String];
      if (s == null) continue;
      s.state = (r['state'] as String?) ?? s.state;
      s.progress = (r['progress'] as num).toDouble();
      s.burden = (r['burden'] as num).toDouble();
      s.thought = (r['thought'] as String?) ?? s.thought;
      s.alive = r['alive'] == true;
    }
    return st;
  }

  factory SaveData.fromJson(Map<String, dynamic> json) => SaveData(
        createdAt: (json['createdAt'] as String?) ?? '',
        seed: (json['seed'] as String?) ?? '',
        seedHash: (json['seedHash'] as String?) ?? '',
        params: (json['params'] as Map<String, dynamic>?) ?? <String, dynamic>{},
        tick: (json['tick'] as num?)?.toInt() ?? 0,
        cycle: (json['cycle'] as num?)?.toInt() ?? 1,
        blackTide: (json['blackTide'] as num?)?.toDouble() ?? 0.0,
        entropy: (json['entropy'] as num?)?.toDouble() ?? 0.0,
        equation: (json['equation'] as num?)?.toDouble() ?? 0.0,
        sparksTaken: (json['sparksTaken'] as num?)?.toInt() ?? 0,
        world: (json['world'] as Map<String, dynamic>?) ?? <String, dynamic>{},
        checksum: (json['checksum'] as String?) ?? '',
      );
}
