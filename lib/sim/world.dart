/// world —— L2 世界推进规则（R-AMP-09/10，手册 §2.8 / §6.5）。
///
/// 从旧版 Python `attic/py-2026-11/sim/world.py` 忠实移植。因果链：
/// 黑潮扩张 → 城邦侵蚀 → 泰坦失衡 → 黄金裔逐火 → 火种集齐触发再创世
/// → 毁灭方程式推进。
///
/// 与旧版唯一有意差异：RNG 从 `random.Random` 换成自实现 `Prng`
/// （R-AMP-09 禁止平台 random）。每 tick 按 `(seed, cycle, tick)` 重建
/// PRNG，保持「纯函数 (seed, cycle, tick) → 状态」语义。
///
/// 倍速不参与推进、不参与 PRNG（改倍速不改结局，§6.5）。
library;

import 'dart:math' as math;

import 'calendar.dart';
import 'canon.dart';
import 'prng.dart';

double _clamp(double v, [double lo = 0.0, double hi = 1.0]) =>
    v < lo ? lo : (v > hi ? hi : v);

class CityState {
  String id;
  int pop;
  double orderV;
  double faith;
  double tide;
  bool fallen;
  String mood;

  CityState({
    required this.id,
    required this.pop,
    required this.orderV,
    required this.faith,
    required this.tide,
    this.fallen = false,
    this.mood = '如常',
  });

  double get exposure => math.min(1.0, tide * 0.75 + (1 - orderV) * 0.25);
}

class TitanState {
  String id;
  bool taken;
  double imbalance;
  String mood;
  TitanState({required this.id, this.taken = false, this.imbalance = 0.0,
    this.mood = '沉睡'});
}

class ScionState {
  String id;
  String state;
  double progress;
  double burden;
  String thought;
  bool alive;
  ScionState({required this.id, this.state = '在途', this.progress = 0.0,
    this.burden = 0.0, this.thought = '', this.alive = true});
}

class Beat {
  final String kind;
  final String textZh;
  final String? subject;
  final String? place;
  final int severity;
  Beat({required this.kind, required this.textZh, this.subject, this.place,
    this.severity = 1});
}

/// 城邦对黑潮敏感度（design，与 Python 原值一致）。
const Map<String, double> _sens = <String, double>{
  'okhema': 0.30, 'janusopolis': 1.05, 'kremnos': 1.55, 'epiphany': 0.95,
  'styxias': 1.15, 'aidonia': 1.35, 'dolos': 1.20, 'elysiae': 1.10,
  'twilight_eye': 1.25, 'genesis_vortex': 0.0,
};
const Map<String, double> _shelter = <String, double>{
  'okhema': 1.0, 'janusopolis': 0.60, 'kremnos': 0.15, 'epiphany': 0.55,
  'styxias': 0.45, 'aidonia': 0.12, 'dolos': 0.10, 'elysiae': 0.55,
  'twilight_eye': 0.50, 'genesis_vortex': 0.0,
};

class WorldState {
  final int seed;
  int tick;
  int cycle;
  double blackTide;
  double entropy;
  double equation;
  int sparksTaken;
  final Map<String, CityState> cities;
  final Map<String, TitanState> titans;
  final Map<String, ScionState> scions;

  WorldState({
    required this.seed,
    this.tick = 0,
    this.cycle = 1,
    this.blackTide = 0.02,
    this.entropy = 0.10,
    this.equation = 0.0,
    this.sparksTaken = 0,
    required this.cities,
    required this.titans,
    required this.scions,
  });

  /// 按官方时点起手：已入幻灭世，唯奥赫玛低侵蚀。
  factory WorldState.fresh(int seed, {int tick = 0}) {
    final Map<String, CityState> cities = <String, CityState>{};
    for (final Map<String, dynamic> c in canonCities) {
      final String id = c['id'] as String;
      cities[id] = CityState(
        id: id,
        pop: canonInitPop[id] ?? 50000,
        orderV: canonInitOrder[id] ?? 0.72,
        faith: canonInitFaith[id] ?? 0.75,
        tide: canonInitTide[id] ?? 0.03,
      );
    }
    final Map<String, TitanState> titans = <String, TitanState>{};
    for (final Map<String, dynamic> t in canonTitans) {
      final String id = t['id'] as String;
      titans[id] = TitanState(id: id);
    }
    final Map<String, ScionState> scions = <String, ScionState>{};
    for (final Map<String, dynamic> s in canonScions) {
      final String id = s['id'] as String;
      scions[id] = ScionState(id: id);
    }
    return WorldState(
      seed: seed,
      tick: tick,
      blackTide: 0.66,
      entropy: 0.42,
      cities: cities,
      titans: titans,
      scions: scions,
    );
  }

  Moment get moment => fromTick(tick, seed);

  Map<String, dynamic> get epoch {
    if (blackTide < 0.35) return canonEpochs[1];
    if (blackTide < 0.60) return canonEpochs[2];
    return canonEpochs[3];
  }

  Map<String, dynamic> get pipelineStage {
    int idx = 0;
    for (int i = 0; i < canonPipeline.length; i++) {
      if (equation * 100 >= (canonPipeline[i]['progress'] as num) - 1e-9) {
        idx = i;
      }
    }
    return canonPipeline[idx];
  }

  /// (seed, cycle, tick) → PRNG。自实现，跨平台位对齐。
  Prng tickRng() => Prng.fromBigInt(_andSeed(seed * 1000003 + cycle * 9176 + tick * 7919));
}

BigInt _andSeed(int v) => BigInt.from(v) & BigInt.parse('FFFFFFFFFFFFFFFF', radix: 16);

const List<String> _moodRules = <String>['崩解', '惶惶', '戒备', '不安', '如常'];
const List<double> _moodThresholds = <double>[0.85, 0.65, 0.45, 0.25, 0.10];
String _cityMood(CityState c) {
  final double stress = c.tide * 0.7 + (1 - c.orderV) * 0.4 + (1 - c.faith) * 0.3;
  for (int i = 0; i < _moodRules.length; i++) {
    if (stress >= _moodThresholds[i]) return _moodRules[i];
  }
  return '安宁';
}

const List<String> _titanMoods = <String>['狂乱', '震怒', '不宁', '辗转', '低语'];
const List<double> _titanThresholds = <double>[0.80, 0.60, 0.40, 0.20, 0.05];
String _titanMood(double imb) {
  for (int i = 0; i < _titanMoods.length; i++) {
    if (imb >= _titanThresholds[i]) return _titanMoods[i];
  }
  return '沉睡';
}

String _periodWord(int period) => canonPeriods[period]['zh'] as String;

/// 推进一拍，返回这段时间发生的事。
List<Beat> advance(WorldState st) {
  st.tick += 1;
  final Prng rng = st.tickRng();
  final List<Beat> beats = <Beat>[];
  final Moment moment = st.moment;

  final List<TitanState> liveTitans =
      st.titans.values.where((t) => !t.taken).toList();
  final double meanImb = liveTitans.isEmpty
      ? 1.0
      : liveTitans.map((t) => t.imbalance).reduce((a, b) => a + b) /
          liveTitans.length;

  // 1) 黑潮本体：趋近 0.985 的渐近线。
  final double pressure =
      1.0 + st.entropy * 1.6 + meanImb * 1.0 + (st.cycle - 1) * 0.12;
  st.blackTide = _clamp(
    st.blackTide + 0.000045 * pressure * (0.985 - st.blackTide), 0.0, 0.985,
  );

  if (rng.nextDouble() < 0.005) {
    final double surge = rng.uniform(0.0015, 0.008);
    st.blackTide = _clamp(st.blackTide + surge, 0.0, 0.985);
    beats.add(Beat(
      kind: '黑潮',
      textZh: '黑潮在${moment.seasonZh}的${_periodWord(moment.period)}忽然抬升，'
          '这一拍多漫出 ${(surge * 100).toStringAsFixed(1)} 个百分点。',
      place: '全境',
      severity: 3,
    ));
  }

  // 2) 城邦。
  for (final MapEntry<String, CityState> entry in st.cities.entries) {
    final String cid = entry.key;
    final CityState city = entry.value;
    if (cid == 'genesis_vortex') continue;
    if (city.fallen) {
      city.pop = math.max(0, (city.pop * 0.9997).toInt());
      city.tide = _clamp(city.tide * 0.99995, 0.0, 1.15);
      continue;
    }
    final double sens = _sens[cid] ?? 1.0;
    final double shelter = _shelter[cid] ?? 0.5;
    final double tideTarget =
        _clamp(st.blackTide * sens * (1.0 - shelter * 0.48), 0.0, 1.10);
    final double resist = 1.0 - city.faith * 0.20 - city.orderV * 0.08;
    city.tide = _clamp(
      city.tide + (tideTarget - city.tide) * 0.0014 * math.max(0.45, resist),
      0.0,
      1.10,
    );
    final double orderTarget =
        _clamp(1.0 - city.tide * 0.68 - (1 - city.faith) * 0.18, 0.06, 1.0);
    final double faithTarget = _clamp(0.95 - city.tide * 0.52, 0.05, 1.0);
    city.orderV = _clamp(city.orderV + (orderTarget - city.orderV) * 0.0018);
    city.faith = _clamp(city.faith + (faithTarget - city.faith) * 0.0012);
    if (city.tide > 0.55) {
      city.pop = (city.pop * (1 - (city.tide - 0.55) * 0.00035)).toInt();
    }
    if (city.tide > 0.97 && rng.nextDouble() < 0.0025) {
      city.fallen = true;
      final Map<String, dynamic>? info = cityById(cid);
      beats.add(Beat(
        kind: '失守',
        textZh: info != null
            ? '${info['zh']}${info['fallen']}'
            : '$cid 已失守',
        subject: cid,
        place: cid,
        severity: 5,
      ));
    }
    city.mood = _cityMood(city);
  }

  // 3) 泰坦失衡缓慢累积，夺火后安眠。
  for (final TitanState titan in st.titans.values) {
    if (titan.taken) {
      titan.imbalance = _clamp(titan.imbalance * 0.995);
      titan.mood = '安眠';
      continue;
    }
    double local = 0.0;
    for (final Map<String, dynamic> pc in citiesOfTitan(titan.id)) {
      final CityState? cs = st.cities[pc['id'] as String];
      if (cs != null) local = math.max(local, cs.tide);
    }
    titan.imbalance = _clamp(
      titan.imbalance + 0.000026 + local * 0.000070 + st.blackTide * 0.000045,
    );
    titan.mood = _titanMood(titan.imbalance);
  }

  // 4) 黄金裔逐火。
  beats.addAll(_advanceScions(st, rng));

  // 5) 熵与方程式。
  st.entropy = _clamp(st.entropy + 0.000008 + st.blackTide * 0.000012);
  final double eqTarget =
      (math.min(st.sparksTaken, 12) / 12.0) * 0.97;
  st.equation = _clamp(
    st.equation + (eqTarget - st.equation) * 0.0009 + st.entropy * 0.000008,
  );

  // 6) 时段专属日常。
  beats.addAll(_periodBeats(st, rng, moment));
  return beats;
}

List<Beat> _advanceScions(WorldState st, Prng rng) {
  final List<Beat> beats = <Beat>[];
  for (final Map<String, dynamic> scion in canonScions) {
    final String id = scion['id'] as String;
    final ScionState ss = st.scions[id]!;
    if (!ss.alive) continue;
    final Map<String, dynamic>? titan = titanOfSpark(scion['spark'] as String);
    if (titan == null) {
      beats.addAll(_advanceGenesis(st, scion, ss, rng));
      continue;
    }
    final TitanState ts = st.titans[titan['id'] as String]!;
    if (ts.taken) {
      if (ss.state != '半神') {
        ss.state = '半神';
        ss.progress = 1.0;
      }
      continue;
    }
    final String cityId = (scion['city'] as String?) ?? '';
    final CityState? city = st.cities[cityId];
    final double faith = city?.faith ?? 0.55;
    final double resistance = 0.00016 * (1.0 + ts.imbalance * 1.4);
    final double drive = 0.00030 +
        faith * 0.00026 +
        st.blackTide * 0.00014 +
        rng.uniform(0.0, 0.00014);
    ss.progress = _clamp(ss.progress + drive - resistance);
    ss.burden = _clamp(ss.burden + 0.00010 + ts.imbalance * 0.00014);
    if (ss.progress >= 1.0 && rng.nextDouble() < 0.025) {
      ts.taken = true;
      ts.imbalance = 0.0;
      st.sparksTaken += 1;
      ss.state = '半神';
      ss.progress = 1.0;
      beats.add(Beat(
        kind: '夺火',
        textZh: '「${scion['spark']}」火种归位。${scion['zh']}自'
            '${titan['zh']}的心口取出它，第 ${st.sparksTaken} 枚。',
        subject: id,
        place: scion['city'] as String?,
        severity: 5,
      ));
    }
  }
  return beats;
}

List<Beat> _advanceGenesis(
    WorldState st, Map<String, dynamic> scion, ScionState ss, Prng rng) {
  final List<Beat> beats = <Beat>[];
  if (st.sparksTaken < 12) {
    if (ss.progress > 0.0) ss.progress = 0.0;
    ss.state = '未成形';
    return beats;
  }
  ss.state = '将成';
  for (final Map<String, dynamic> p in canonPipeline) {
    if (st.equation * 100 >= (p['progress'] as num) - 1e-9) {
      ss.state = (p['progress'] as num) < 99 ? '将成' : '已成形';
    }
  }
  ss.progress = _clamp(st.equation);
  ss.burden = _clamp(ss.burden + 0.00008);
  if (st.equation >= 0.92 && rng.nextDouble() < 0.02) {
    ss.progress = 1.0;
    ss.state = '半神';
    beats.add(Beat(
      kind: '夺火',
      textZh: '「创世」火种成立了。它不是从谁的心口取出来的，'
          '是${scion['zh']}想起来自己就是那一枚。',
      subject: scion['id'] as String?,
      place: scion['city'] as String?,
      severity: 5,
    ));
  }
  return beats;
}

/// 时段日常文案（design，与 Python 原值一致）。
const Map<int, Map<String, List<String>>> _periodAmbient =
    <int, Map<String, List<String>>>{
  0: <String, List<String>>{
    'okhema': <String>['云石市集支起第一排棚子，打水的人排到刻法勒广场边。', '有信徒在阶前祷告，祷词念到一半就忘了下一句。'],
    'kremnos': <String>['号角吹第一遍，兵营的铁门齐声拉开。', '新兵在悬锋巨剑下排队领刀，无人说话。'],
    'epiphany': <String>['树庭的抄写员借着晨光校对昨日的手稿，错字被刀片刮掉。'],
    'styxias': <String>['港口的潮水退到第三道石阶，渔人把网摊开晒。'],
    'janusopolis': <String>['朝圣者在拜谒步道上等开门，有人已经等了三天。'],
    'elysiae': <String>['风车先转起来，麦浪从远行渡口一路推到村口。'],
    'dolos': <String>['暗号换了，摊主互相使眼色确认。', '有人在侠盗榜前站了一夜，为了抢第一行。'],
    'twilight_eye': <String>['天象画壁上浮出一层薄雾，晖之民说今天不适合起飞。'],
    'aidonia': <String>['钟楼敲第一组钟，雪地上没有脚印。'],
  },
  1: <String, List<String>>{
    'okhema': <String>['云石天宫的辩论从浴池里开始，一直吵到流憩大厅。', '半神议院开前庭会，元老们把同一句话说了三种说法。'],
    'epiphany': <String>['启蒙王座下面有人在推演一个无解的式子，粉笔断了三次。', '友爱之馆里两派学徒为一句注释吵到午间。'],
    'janusopolis': <String>['预言书库录下今日的仪式，抄本第七行留白。'],
    'kremnos': <String>['操演场上刀盾相击，教习只说了一个字：轻。'],
    'twilight_eye': <String>['雨之民在关塞悬廊试雷，回声闷在骨械里。'],
    'styxias': <String>['涌泉歌庭的乐声渐高，有人开始在池边睡去。'],
    'aidonia': <String>['祭司抄写亡者名录，笔尖结了薄冰。'],
    'dolos': <String>['黑市最热闹的时候，没人承认自己来买东西。'],
    'elysiae': <String>['孩子在迷路迷境的树洞口放了一小把麦子。'],
  },
  2: <String, List<String>>{
    'okhema': <String>['哈托努斯铁匠铺的火升到最旺，锤声盖过了市集的叫卖。', '黎明池换水，热气把整条廊道糊成一片白。'],
    'kremnos': <String>['战士在城墙上练投矛，落点比昨日远了半步。', '祭典场在搭台子，木料是从旧王宫拆下来的。'],
    'epiphany': <String>['学徒被赶去照料奇兽，回来时袖口全是绒毛。', '药圃的花开了，莲食学派记下第一笔花期。'],
    'styxias': <String>['有人在莹骨海床上唱歌，声音顺着海流散得很远。', '眠宫长廊的落地窗全开，风把酒香推出去。'],
    'aidonia': <String>['雪停了一阵，又下起来。', '渡口的船没有来，摆渡人也不在。'],
    'janusopolis': <String>['门径终处传来一声轻响，像有门被推开又关上。'],
    'dolos': <String>['有人把一袋利衡币倒进河里，说这样更容易数。'],
    'twilight_eye': <String>['晖、雨、冬三族在关塞垂井口对峙，谁也没先动。'],
    'elysiae': <String>['祝祭庭院里有人在听欧洛尼斯的低语，什么也没听见。'],
  },
  3: <String, List<String>>{
    'okhema': <String>['离怀之路又聚了些要走的人，守卫照例不拦。', '云石餐厅把最后一锅汤分完，厨子自己没吃上。'],
    'kremnos': <String>['一支小队在此时出城，没让家属送到门口。'],
    'styxias': <String>['宴都城关的乐声慢下来，宾客开始互相道别又都不肯走。'],
    'epiphany': <String>['树庭的灯还亮着，有人在抄最后一页。'],
    'dolos': <String>['暗号巷里换第二批人，第一批揣着钱离开了。'],
    'janusopolis': <String>['朝圣者里有人决定留下，把行囊放在阶上。'],
    'aidonia': <String>['钟楼敲晚间钟，数到十一就停了。'],
    'twilight_eye': <String>['飞空艇陆续归巢，虹霓尽处的光暗下去。'],
    'elysiae': <String>['远行渡口的栈桥上有人站了很久，最后没有上船。'],
  },
  4: <String, List<String>>{
    'okhema': <String>['万帷网的低鸣变轻，传信石版只剩零星几块还亮着。', '黎明机器把影子拉得很短，街上看不见人。'],
    'kremnos': <String>['城头只剩下哨，火盆里添了最后一次柴。'],
    'epiphany': <String>['有人偷偷爬上献身拱心，被金蝶挡了回来。'],
    'styxias': <String>['池水凉了，最后一个客人在池边睡着。'],
    'dolos': <String>['贼星划过，赌徒们抬头看了一眼，继续押注。'],
    'aidonia': <String>['雪把钟声吞了大半，只余闷响。'],
    'janusopolis': <String>['命运宸扉自己开了一条缝，又合上。'],
    'twilight_eye': <String>['关塞颅顶上有人守着天幕，替所有人睁着眼。'],
    'elysiae': <String>['迷路迷境的灯亮起来，只有孩子看得见。'],
  },
};

const List<String> _omens = <String>[
  '晨昏之眼在天顶睁开了一线，这一段的白日比往常长出半刻。',
  '夜里的星辰错了一格位置。观星者记下来，又划掉了。',
  '有人听见大门在远处开合，但这一段并没有人进出。',
  '海面浮起一层金粉，捞起来是盐。',
  '一整片林子在同一时刻转向了同一个方向。',
  '贼星发了红光。老人说这是红月将至的征兆，计划会受挫。',
  '传信石版同时收到一条空讯息，发件人不存在。',
];

List<Beat> _periodBeats(WorldState st, Prng rng, Moment m) {
  final List<Beat> beats = <Beat>[];
  final int picks = 1 + (rng.nextDouble() < 0.22 ? 1 : 0);
  final List<CityState> living = st.cities.values
      .where((c) => !c.fallen && c.id != 'genesis_vortex')
      .toList();
  final Map<String, List<String>>? poolForPeriod = _periodAmbient[m.period];
  for (int i = 0; i < picks; i++) {
    if (living.isEmpty) break;
    final CityState city = living[rng.nextInt(living.length)];
    final List<String>? pool = poolForPeriod?[city.id];
    if (pool == null || pool.isEmpty) continue;
    beats.add(Beat(
      kind: '日常',
      textZh: pool[rng.nextInt(pool.length)],
      place: city.id,
      severity: 1,
    ));
  }
  if (rng.nextDouble() < 0.020) {
    beats.add(Beat(
      kind: '异象',
      textZh: _omens[rng.nextInt(_omens.length)],
      place: '全境',
      severity: 2,
    ));
  }
  if (m.isRestDay && m.period == 0) {
    beats.add(Beat(
      kind: '历法',
      textZh: '今日是本周第七日，休息日。刻法勒将这日定为欧洛尼斯昏睡之时，市集不开，学堂停讲。',
      place: '全境',
      severity: 1,
    ));
  }
  if (m.day == 1 && m.period == 0) {
    final Map<String, dynamic> mi = m.monthInfo;
    beats.add(Beat(
      kind: '历法',
      textZh: '${mi['zh']}到了。${mi['meaning']}',
      place: '全境',
      severity: 2,
    ));
  }
  if (m.isRedMoonMonth && m.period == 0) {
    beats.add(Beat(
      kind: '历法',
      textZh: '机缘月多出了幽灵般的一日。这一年是「红月」——赌徒与窃贼把它当作自己的幸运日，暗杀与阴谋往往随之而来。',
      place: 'dolos',
      severity: 3,
    ));
  }
  return beats;
}

bool shouldRecreate(WorldState st) =>
    st.sparksTaken >= 12 && st.equation >= 0.92;

/// 再创世后重置：火种归零，城邦从废墟重立。
void retideForCycle(WorldState st) {
  st.cycle += 1;
  st.blackTide = 0.02;
  st.entropy = _clamp(0.10 + st.cycle * 0.01);
  st.sparksTaken = 0;
  for (final CityState c in st.cities.values) {
    c.tide = canonInitTide[c.id] ?? 0.03;
    c.orderV = canonInitOrder[c.id] ?? 0.72;
    c.faith = canonInitFaith[c.id] ?? 0.75;
    c.fallen = false;
    c.pop = canonInitPop[c.id] ?? 50000;
    c.mood = '如常';
  }
  for (final TitanState t in st.titans.values) {
    t.taken = false;
    t.imbalance = 0.0;
    t.mood = '沉睡';
  }
  for (final ScionState s in st.scions.values) {
    s.state = '在途';
    s.progress = 0.0;
    s.burden = 0.0;
    s.thought = '';
  }
}
