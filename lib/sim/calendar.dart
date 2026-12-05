/// calendar —— 光历：官方历法的实现。
///
/// 忠实移植自 attic/py-2026-11/sim/calendar.py。红月闰日判定复刻了
/// CPython `random.Random(int).random()`（MT19937 + init_by_array + res53），
/// 因此与旧模拟层在同一 (year, seed) 下结果完全一致；全程 BigInt 位运算，
/// 跨平台与 prng.dart 的 R-AMP-09 约束一致，未使用 dart:math 的 Random。
library;

import 'canon.dart';

// ---------------------------------------------------------------------------
// 常量（与 Python 同名同值）
// ---------------------------------------------------------------------------
const int daysPerWeek = 7;
const int weeksPerMonth = 4;
const int daysPerMonth = daysPerWeek * weeksPerMonth; // 28
const int monthsPerYear = 12;
const int baseDaysPerYear = daysPerMonth * monthsPerYear; // 336
final int periodsPerDay = canonPeriods.length; // 5
final int ticksPerDay = periodsPerDay; // 一个 tick = 一个时段

// 主线开始时为光历 4931 年。世界从这一年的门关月一日、门扉时初刻开始演算。
const int startYear = 4931;
const int startMonth = 1;
const int startDay = 1;

const List<String> _weekdayNames = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
const List<String> _keNames = ['一', '二', '三', '四'];

// ---------------------------------------------------------------------------
// CPython 兼容 MT19937（仅用于复刻旧历法的红月判定）
// ---------------------------------------------------------------------------
final BigInt _mask32 = BigInt.parse('FFFFFFFF', radix: 16);
final BigInt _upperMask = BigInt.parse('80000000', radix: 16);
final BigInt _lowerMask = BigInt.parse('7FFFFFFF', radix: 16);
final BigInt _matrixA = BigInt.parse('9908B0DF', radix: 16);
final BigInt _temperB = BigInt.parse('9D2C5680', radix: 16);
final BigInt _temperC = BigInt.parse('EFC60000', radix: 16);
final BigInt _one = BigInt.one;
final BigInt _zero = BigInt.zero;

class _PyMt19937 {
  static const int _n = 624;
  static const int _m = 397;

  final List<BigInt> _state = List<BigInt>.filled(_n, BigInt.zero);
  int _index = _n;

  /// key 为 little-endian 的 32 位字，等同 CPython `init_by_array`。
  _PyMt19937(List<BigInt> key) {
    _initGenrand(19650218);
    var i = 1;
    var j = 0;
    var k = _n > key.length ? _n : key.length;
    for (; k > 0; k--) {
      final prev = _state[i - 1];
      _state[i] = ((_state[i] ^
                  ((prev ^ (prev >> 30)) * BigInt.from(1664525))) +
              key[j] +
              BigInt.from(j)) &
          _mask32;
      i++;
      j++;
      if (i >= _n) {
        _state[0] = _state[_n - 1];
        i = 1;
      }
      if (j >= key.length) j = 0;
    }
    for (k = _n - 1; k > 0; k--) {
      final prev = _state[i - 1];
      _state[i] = ((_state[i] ^
                  ((prev ^ (prev >> 30)) * BigInt.from(1566083941))) -
              BigInt.from(i)) &
          _mask32;
      i++;
      if (i >= _n) {
        _state[0] = _state[_n - 1];
        i = 1;
      }
    }
    _state[0] = _upperMask;
  }

  void _initGenrand(int seed) {
    _state[0] = BigInt.from(seed) & _mask32;
    for (var i = 1; i < _n; i++) {
      final prev = _state[i - 1];
      _state[i] =
          ((BigInt.from(1812433253) * (prev ^ (prev >> 30))) + BigInt.from(i)) &
              _mask32;
    }
    _index = _n;
  }

  BigInt _nextUint32() {
    if (_index >= _n) {
      for (var kk = 0; kk < _n - _m; kk++) {
        final y = (_state[kk] & _upperMask) | (_state[kk + 1] & _lowerMask);
        _state[kk] = _state[kk + _m] ^
            (y >> 1) ^
            ((y & _one) == _zero ? _zero : _matrixA);
      }
      for (var kk = _n - _m; kk < _n - 1; kk++) {
        final y = (_state[kk] & _upperMask) | (_state[kk + 1] & _lowerMask);
        _state[kk] = _state[kk + (_m - _n)] ^
            (y >> 1) ^
            ((y & _one) == _zero ? _zero : _matrixA);
      }
      final y = (_state[_n - 1] & _upperMask) | (_state[0] & _lowerMask);
      _state[_n - 1] = _state[_m - 1] ^
          (y >> 1) ^
          ((y & _one) == _zero ? _zero : _matrixA);
      _index = 0;
    }
    var y = _state[_index++];
    y ^= y >> 11;
    y ^= (y << 7) & _temperB;
    y ^= (y << 15) & _temperC;
    y ^= y >> 18;
    return y & _mask32;
  }

  /// CPython `random.random()`：genrand_res53。
  double randomDouble() {
    final a = _nextUint32() >> 5;
    final b = _nextUint32() >> 6;
    return (a.toDouble() * 67108864.0 + b.toDouble()) *
        (1.0 / 9007199254740992.0);
  }
}

/// 把 BigInt 拆成 little-endian 32 位字（Python `random.seed(int)` 取绝对值）。
List<BigInt> _seedWords(BigInt value) {
  var n = value.abs();
  if (n == BigInt.zero) return <BigInt>[BigInt.zero];
  final words = <BigInt>[];
  while (n > BigInt.zero) {
    words.add(n & _mask32);
    n >>= 32;
  }
  return words;
}

/// 同一 (seed, year) 的红月结果缓存：累积表扩展时会反复访问同一批年份。
final Map<String, bool> _redMoonCache = <String, bool>{};

/// 机缘月是否多出闰日（红月）。由年份与种子确定，同一年永远同一结果。
/// 对应 Python `random.Random(seed * 7919 + year * 104729).random() < 0.33`。
bool isRedMoon(int year, int seed) {
  final key = '$seed:$year';
  final cached = _redMoonCache[key];
  if (cached != null) return cached;
  final mixed = BigInt.from(seed) * BigInt.from(7919) +
      BigInt.from(year) * BigInt.from(104729);
  final result = _PyMt19937(_seedWords(mixed)).randomDouble() < 0.33;
  _redMoonCache[key] = result;
  return result;
}

int daysInYear(int year, int seed) =>
    baseDaysPerYear + (isRedMoon(year, seed) ? 1 : 0);

int daysInMonth(int year, int month, int seed) {
  if (month == monthsPerYear) {
    return daysPerMonth + (isRedMoon(year, seed) ? 1 : 0);
  }
  return daysPerMonth;
}

// ---------------------------------------------------------------------------
// 时刻
// ---------------------------------------------------------------------------

/// 一个具体时刻（frozen，与 Python `@dataclass(frozen=True)` 对应）。
class Moment {
  final int year;
  final int month;
  final int day; // 月内第几天，1 起
  final int period; // 0..4，对应 canonPeriods 下标
  final int ke; // 0..4，第几刻，0 为「初刻」
  final int tick; // 自演算起点起的时段总数

  const Moment({
    required this.year,
    required this.month,
    required this.day,
    required this.period,
    required this.ke,
    required this.tick,
  });

  // -- 展示 -----------------------------------------------------------
  Map<String, dynamic> get monthInfo => monthByIdx(month)!;

  Map<String, dynamic> get periodInfo => canonPeriods[period];

  /// 周内第几天，1 起，7 为周日（休息日）。
  int get weekday => (day - 1) % daysPerWeek + 1;

  /// day=1 视为周一，与「第七天为休息日」对应。
  String get weekdayZh => _weekdayNames[weekday % 7];

  bool get isRestDay => weekday == daysPerWeek;

  bool get isRedMoonMonth => month == monthsPerYear && day > daysPerMonth;

  String get dateZh => '光历 $year 年 ${monthInfo['zh']} $day 日';

  String get timeZh {
    final keZh = ke == 0 ? '初刻' : '${_keNames[ke - 1]}刻';
    return '${periodInfo['zh']}$keZh';
  }

  String get fullZh => '$dateZh · $timeZh';

  String get seasonZh => monthInfo['season'] as String;

  Map<String, dynamic> toDict() => {
        'year': year,
        'month': month,
        'day': day,
        'period': period,
        'ke': ke,
        'tick': tick,
        'date_zh': dateZh,
        'time_zh': timeZh,
        'full_zh': fullZh,
        'month_zh': monthInfo['zh'],
        'month_titan': monthInfo['titan'],
        'season_zh': seasonZh,
        'weekday_zh': weekdayZh,
        'is_rest_day': isRestDay,
        'is_red_moon': isRedMoonMonth,
      };
}

// ---------------------------------------------------------------------------
// tick → 日历反解
// ---------------------------------------------------------------------------

/// 缓存每年的天数，用于 tick → 日历的反解。key = `seed:nYears`。
final Map<String, List<int>> _cumulativeCache = <String, List<int>>{};

/// 前 n 年的累积天数（不含第 n 年）。对应 Python `_cumulative`。
List<int> _cumulative(int seed, int nYears) {
  final key = '$seed:$nYears';
  final cached = _cumulativeCache[key];
  if (cached != null) return cached;
  final acc = <int>[0];
  var total = 0;
  for (var i = 0; i < nYears; i++) {
    total += daysInYear(startYear + i, seed);
    acc.add(total);
  }
  _cumulativeCache[key] = acc;
  return acc;
}

/// 把时段序号换算成具体时刻。
Moment fromTick(int tick, int seed) {
  final t = tick < 0 ? 0 : tick;
  final dayIndex = t ~/ ticksPerDay;
  final period = t % ticksPerDay;
  const int ke = 0; // 一个 tick 就是一个时段；「刻」演算不细到这一层

  // 按需扩展累积表，避免演算跑过 400 年后静默错位。
  var years = 400;
  var acc = _cumulative(seed, years);
  while (dayIndex >= acc.last) {
    years *= 2;
    acc = _cumulative(seed, years);
  }
  var yearOffset = 0;
  while (yearOffset + 1 < acc.length && dayIndex >= acc[yearOffset + 1]) {
    yearOffset++;
  }
  final year = startYear + yearOffset;
  var rest = dayIndex - acc[yearOffset];

  var month = 1;
  while (month <= monthsPerYear) {
    final dm = daysInMonth(year, month, seed);
    if (rest < dm) break;
    rest -= dm;
    month++;
  }
  if (month > monthsPerYear) {
    month = monthsPerYear;
    rest = daysInMonth(year, month, seed) - 1;
  }

  return Moment(
    year: year,
    month: month,
    day: rest + 1,
    period: period,
    ke: ke,
    tick: t,
  );
}

int ticksPerYear(int year, int seed) => daysInYear(year, seed) * ticksPerDay;

/// 给界面用的历法说明，全部有官方出处。
List<String> describeRules() => [
      '每月 $weeksPerMonth 周、每周 $daysPerWeek 天，故每月 $daysPerMonth 天；第七天为休息日。',
      '一年 $monthsPerYear 月，共 $baseDaysPerYear 天；机缘月若多出闰日，则为「红月」，全年 ${baseDaysPerYear + 1} 天。',
      '一天分 $periodsPerDay 个时段，每时段五刻。本演算以一个时段为一拍。',
      '纪年为光历。星穹列车抵达时为光历 $startYear 年。',
    ];
