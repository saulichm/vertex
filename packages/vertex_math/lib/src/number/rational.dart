/// Exact BigInt helpers: roots, powers, factorial, combinatorics.
abstract final class Rational {
  /// Integer square root (rounded down). [n] ≥ 0.
  static BigInt intSqrt(BigInt n) {
    if (n.isNegative) {
      throw ArgumentError('Negative argument.', 'n');
    }
    if (n < BigInt.two) return n;
    var x = BigInt.one << ((n.bitLength + 1) >> 1);
    while (true) {
      final y = (x + n ~/ x) >> 1;
      if (y >= x) return x;
      x = y;
    }
  }

  /// Exact k-th root of [n], or `null` if [n] is not a k-th power.
  ///
  /// [k] ≥ 1. Negative [n] can only be solved exactly for odd [k].
  static BigInt? exactKthRoot(BigInt n, int k) {
    if (k <= 0) {
      throw ArgumentError('k must be positive.', 'k');
    }
    if (k == 1) return n;
    if (n == BigInt.zero) return BigInt.zero;
    final negative = n.isNegative;
    if (negative && k.isEven) return null;
    final a = n.abs();
    // Newton iteration, starting value above the root.
    var x = BigInt.one << ((a.bitLength ~/ k) + 1);
    final bigK = BigInt.from(k);
    final bigK1 = BigInt.from(k - 1);
    for (var i = 0; i < 2000; i++) {
      final xPowK1 = x.pow(k - 1);
      if (xPowK1 == BigInt.zero) break;
      final y = (bigK1 * x + a ~/ xPowK1) ~/ bigK;
      if ((y - x).abs() <= BigInt.one) {
        x = y;
        break;
      }
      if (y <= BigInt.zero) {
        x = BigInt.one;
        break;
      }
      x = y;
    }
    // Adjust to the floor (Newton lands at most a few steps off).
    var guard = 0;
    while (x.pow(k) > a && guard++ < 100000) {
      x -= BigInt.one;
    }
    guard = 0;
    while ((x + BigInt.one).pow(k) <= a && guard++ < 100000) {
      x += BigInt.one;
    }
    if (x.pow(k) != a) return null;
    return negative ? -x : x;
  }

  /// Integer division, rounded down. [den] ≠ 0 (any sign).
  static BigInt floorDiv(BigInt num, BigInt den) {
    if (den == BigInt.zero) {
      throw ArgumentError('Division by zero.', 'den');
    }
    var n = num;
    var d = den;
    if (d.isNegative) {
      n = -n;
      d = -d;
    }
    var q = n ~/ d;
    if (n.isNegative && n % d != BigInt.zero) q -= BigInt.one;
    return q;
  }

  /// Integer division, rounded up. [den] ≠ 0 (any sign).
  static BigInt ceilDiv(BigInt num, BigInt den) {
    if (den == BigInt.zero) {
      throw ArgumentError('Division by zero.', 'den');
    }
    var n = num;
    var d = den;
    if (d.isNegative) {
      n = -n;
      d = -d;
    }
    var q = n ~/ d;
    if (!n.isNegative && n % d != BigInt.zero) q += BigInt.one;
    return q;
  }

  /// Magnitude limit for power-of-ten exponents of literals (m·10^e).
  static const int maxDecimalExponent = 5000;

  /// Clamps the power-of-ten exponent [e] of a literal [num]/[den]·10^e.
  ///
  /// Beyond ±([maxDecimalExponent] + mantissa length) the value is
  /// certainly above 10^5000 or below 10^−5000, far outside the bit
  /// limit: the result (overflow or underflow to 0) stays the same, but
  /// 10^e is no longer computed at a huge size.
  static int clampDecimalExponent(BigInt e, BigInt num, BigInt den) {
    final len = num.abs().bitLength > den.bitLength
        ? num.abs().bitLength
        : den.bitLength;
    final limit = maxDecimalExponent + len;
    if (e.abs() <= BigInt.from(limit)) return e.toInt();
    return e.isNegative ? -(limit + 1) : limit + 1;
  }

  /// 10^[e], [e] ≥ 0.
  static BigInt pow10(int e) {
    if (e < 0) {
      throw ArgumentError('Negative exponent.', 'e');
    }
    return BigInt.from(10).pow(e);
  }

  /// `true` if [n] (> 0) only has the prime factors 2 and 5.
  ///
  /// Then 1/[n] has a finite decimal representation.
  static bool hasOnlyPrimeFactors25(BigInt n) {
    if (n <= BigInt.zero) return false;
    var rest = n;
    while (rest.isEven) {
      rest >>= 1;
    }
    while (rest % BigInt.from(5) == BigInt.zero) {
      rest ~/= BigInt.from(5);
    }
    return rest == BigInt.one;
  }

  /// Exact factorial, 0 ≤ [n] ≤ 1000.
  static BigInt factorial(int n) {
    if (n < 0 || n > 1000) {
      throw ArgumentError('Out of range 0..1000.', 'n');
    }
    var result = BigInt.one;
    for (var i = 2; i <= n; i++) {
      result *= BigInt.from(i);
    }
    return result;
  }

  /// Exact binomial coefficient, 0 ≤ [k] ≤ [n].
  static BigInt binomial(int n, int k) {
    if (k < 0 || k > n || n < 0) {
      throw ArgumentError('Need 0 <= k <= n.', 'k');
    }
    var kk = k;
    if (kk > n - kk) kk = n - kk;
    var result = BigInt.one;
    for (var i = 1; i <= kk; i++) {
      result = result * BigInt.from(n - kk + i) ~/ BigInt.from(i);
    }
    return result;
  }

  /// Exact permutations n!/(n−k)!, 0 ≤ [k] ≤ [n].
  static BigInt permutations(int n, int k) {
    if (k < 0 || k > n || n < 0) {
      throw ArgumentError('Need 0 <= k <= n.', 'k');
    }
    var result = BigInt.one;
    for (var i = n - k + 1; i <= n; i++) {
      result *= BigInt.from(i);
    }
    return result;
  }
}
