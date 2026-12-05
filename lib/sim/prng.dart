/// prng —— 自实现 PRNG（R-AMP-09 / 手册附 C.2）。
///
/// xoshiro256** + SplitMix64 种子展开，全程用 BigInt 做 64 位运算。
/// 为什么不用 Dart 的 `int`：编译到 Web 时 `int` 是 53 位 double，
/// 64 位 XOR/移位/乘法会丢精度（手册 §C.4）。BigInt 在 Web 与 Native 上
/// 位运算完全一致，满足 R-AMP-09「跨平台位对齐」。慢一点可接受——
/// 模拟层一次验证只跑几百 tick。
///
/// 禁止使用 `dart:math` 的 `Random` / `Math.random`（R-AMP-09）。
library;

/// 64 位掩码 0xFFFFFFFFFFFFFFFF。
final BigInt _mask64 = BigInt.parse('FFFFFFFFFFFFFFFF', radix: 16);

BigInt _and64(BigInt v) => v & _mask64;

BigInt _rotl64(BigInt x, int k) =>
    _and64((x << k) | (x >> (64 - k)));

/// SplitMix64 单步：用于把种子混合成 4 个状态字。
BigInt _mix64(BigInt z) {
  z = _and64((z ^ (z >> 30)) * BigInt.parse('BF58476D1CE4E5B9', radix: 16));
  z = _and64((z ^ (z >> 27)) * BigInt.parse('94D049BB133111EB', radix: 16));
  return _and64(z ^ (z >> 31));
}

/// 字符串种子 → int64（FNV-1a 64，手册附 C.2）。
///
/// 用 BigInt 累乘避免 Web 53 位精度丢失；跨平台同结果。
BigInt hashSeed(String seed) {
  BigInt hash = BigInt.parse('CBF29CE484222325', radix: 16);
  final BigInt prime = BigInt.parse('100000001B3', radix: 16);
  // 种子只允许 ASCII 数字与字母（R-AMP-08），逐 byte 与 UTF-8 一致。
  for (final int b in seed.codeUnits) {
    hash = _and64((hash ^ BigInt.from(b)) * prime);
  }
  return hash;
}

/// xoshiro256** 状态机。
class Prng {
  BigInt _s0;
  BigInt _s1;
  BigInt _s2;
  BigInt _s3;

  Prng(int seed)
      : _s0 = _mix64(BigInt.from(seed)),
        _s1 = _mix64(_and64(BigInt.from(seed) ^
            BigInt.parse('9E3779B97F4A7C15', radix: 16))),
        _s2 = _mix64(_and64(BigInt.from(seed) ^
            BigInt.parse('BF58476D1CE4E5B9', radix: 16))),
        _s3 = _mix64(_and64(BigInt.from(seed) ^
            BigInt.parse('94D049BB133111EB', radix: 16)));

  /// 直接用 64 位种子构造（gate 里由 hashSeed 得到）。
  factory Prng.fromBigInt(BigInt seed) {
    final Prng p = Prng(0);
    final BigInt s = _and64(seed);
    p._s0 = _mix64(s);
    p._s1 = _mix64(_and64(s ^ BigInt.parse('9E3779B97F4A7C15', radix: 16)));
    p._s2 = _mix64(_and64(s ^ BigInt.parse('BF58476D1CE4E5B9', radix: 16)));
    p._s3 = _mix64(_and64(s ^ BigInt.parse('94D049BB133111EB', radix: 16)));
    return p;
  }

  /// 下一枚 uint64。
  BigInt nextU64() {
    final BigInt result = _and64(_rotl64(_and64(_s1 * BigInt.from(5)), 7) *
        BigInt.from(9));
    final BigInt t = _and64(_s1 << 17);
    _s2 ^= _s0;
    _s3 ^= _s1;
    _s1 ^= _s2;
    _s0 ^= _s3;
    _s2 ^= t;
    _s3 = _rotl64(_s3, 45);
    _s0 = _and64(_s0);
    _s1 = _and64(_s1);
    _s2 = _and64(_s2);
    return result;
  }

  /// [0, 1) 均匀分布。用高 53 位保证 double 精度。
  double nextDouble() {
    final BigInt v = nextU64() >> 11; // 53 bits
    return v.toInt() * (1.0 / 9007199254740992.0);
  }

  /// [0, max) 整数。
  int nextInt(int max) => (nextDouble() * max).floor();

  /// [lo, hi) 浮点。
  double uniform(double lo, double hi) => lo + nextDouble() * (hi - lo);
}
