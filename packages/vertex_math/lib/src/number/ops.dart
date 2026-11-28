import 'dart:math' as math;

import '../foundation/errors.dart';
import '../foundation/path.dart';
import '../foundation/result.dart';
import 'rational.dart';
import 'real_math.dart';
import 'value.dart';

/// Exact and approximate arithmetic on [Value] (concept 10.4).
///
/// Rational + rational stays rational; everything else goes through
/// `double`. If a numerator or denominator exceeds [maxBits], the value
/// switches to [RealValue] (exception: `n!` up to 1000 stays exact per
/// the concept). Integer powers stay exact under the same limit.
abstract final class ValueOps {
  /// Bit limit for numerator/denominator (concept 10.4).
  static const int maxBits = 4096;

  /// Loop bound for nCr/nPr (larger results run into overflow).
  static const int maxCombinLoop = 100000;

  /// Integer value of [v] or `null` (magnitude ≤ 2^30).
  static int? asInt(Value v) {
    if (v is RationalValue) {
      if (!v.isInteger || v.num.bitLength > 30) return null;
      return v.num.toInt();
    }
    final d = (v as RealValue).v;
    if (d != d.roundToDouble()) return null;
    if (d.abs() > 1073741824.0) return null;
    return d.toInt();
  }

  /// Applies the bit limit: rationals that are too large become
  /// [RealValue] (or [OverflowError] if `double` is not enough either).
  static Result<Value, MathError> checked(RationalValue v, {EditorPath? at}) {
    if (v.num.bitLength > maxBits || v.den.bitLength > maxBits) {
      final d = robustToDouble(v);
      if (!d.isFinite) return Err(OverflowError(at: at));
      return Ok(RealValue(d));
    }
    return Ok(v);
  }

  /// Robust quotient as a `double`, even if numerator or denominator
  /// alone exceeds the double range (see [RationalValue.quotientToDouble]).
  static double robustToDouble(RationalValue v) =>
      RationalValue.quotientToDouble(v.num, v.den);

  /// Double path for binary basic arithmetic.
  static Result<Value, MathError> _double2(
    double a,
    double b,
    double Function(double x, double y) op, {
    EditorPath? at,
  }) {
    final r = op(a, b);
    if (r.isNaN || !r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  /// Addition.
  static Result<Value, MathError> add(Value a, Value b, {EditorPath? at}) {
    if (a is RationalValue && b is RationalValue) {
      return checked(
        RationalValue(a.num * b.den + b.num * a.den, a.den * b.den),
        at: at,
      );
    }
    return _double2(a.toDouble, b.toDouble, (x, y) => x + y, at: at);
  }

  /// Subtraction.
  static Result<Value, MathError> sub(Value a, Value b, {EditorPath? at}) {
    if (a is RationalValue && b is RationalValue) {
      return checked(
        RationalValue(a.num * b.den - b.num * a.den, a.den * b.den),
        at: at,
      );
    }
    return _double2(a.toDouble, b.toDouble, (x, y) => x - y, at: at);
  }

  static bool _isExactZero(Value v) => v is RationalValue && v.isZero;

  /// Multiplication.
  static Result<Value, MathError> mul(Value a, Value b, {EditorPath? at}) {
    // Only an exact zero makes the product exactly zero; an approximate
    // zero (π − π, an underflow) keeps the result approximate.
    if (_isExactZero(a) || _isExactZero(b)) {
      return Ok(RationalValue.fromInt(0));
    }
    if (a.isZero || b.isZero) return Ok(RealValue(0));
    if (a is RationalValue && b is RationalValue) {
      return checked(RationalValue(a.num * b.num, a.den * b.den), at: at);
    }
    return _double2(a.toDouble, b.toDouble, (x, y) => x * y, at: at);
  }

  /// Division.
  static Result<Value, MathError> div(Value a, Value b, {EditorPath? at}) {
    if (b.isZero) return Err(DivisionByZero(at: at));
    if (_isExactZero(a)) return Ok(RationalValue.fromInt(0));
    if (a.isZero) return Ok(RealValue(0));
    if (a is RationalValue && b is RationalValue) {
      return checked(RationalValue(a.num * b.den, a.den * b.num), at: at);
    }
    return _double2(a.toDouble, b.toDouble, (x, y) => x / y, at: at);
  }

  /// Negation (preserves exactness).
  static Value negate(Value v) => v is RationalValue
      ? RationalValue(-v.num, v.den)
      : RealValue(-(v as RealValue).v);

  /// Power. [fn] names the calling context (`'pow'`, `'sqrt'`, `'root'`).
  static Result<Value, MathError> pow(
    Value base,
    Value exp, {
    EditorPath? at,
    String fn = 'pow',
  }) {
    if (base is RationalValue && exp is RationalValue) {
      return _powRational(base, exp, at: at, fn: fn);
    }
    if (exp is RationalValue) return _powOddRoot(base, exp, at: at, fn: fn);
    final e = exp.toDouble;
    if (base is RationalValue && !base.isNegative && powerUsesLog(base, e)) {
      return _powViaLog(base, e, at: at);
    }
    return _powDouble(base.toDouble, e, at: at, fn: fn);
  }

  /// Smallest normal positive double.
  static const double _minNormal = 2.2250738585072014e-308;

  /// `true` for an exact non-zero value whose double is infinite, zero
  /// or subnormal (1e400, 1e−400): `math.pow` on its double would give a
  /// false overflow or a silent 0.
  static bool _outsideDoubleRange(Value v) {
    if (v is! RationalValue || v.isZero) return false;
    final a = v.toDouble.abs();
    return !a.isFinite || a < _minNormal;
  }

  /// Exponent magnitude from which a power of an exact base between 1/2
  /// and 2 is computed through its exact logarithm.
  ///
  /// `math.pow` works on the double of the base, whose rounding error
  /// (up to 1.1e-16) is multiplied by the exponent: `(1 + 1e-10)^(1e10)`
  /// would be wrong from the seventh digit. Below this magnitude that
  /// error stays under 2e-15 and `math.pow` is the more accurate kernel.
  static const double logPowerExponent = 16;

  /// `true` if the approximate power `base^exponent` of the exact
  /// [base] is computed as `exp(exponent · ln|base|)` with the exact
  /// logarithm ([ln]) instead of `math.pow` on the double of the base:
  /// for a base outside the double range, and for a base between 1/2
  /// and 2 (other than ±1) with a large [exponent]
  /// ([logPowerExponent]).
  ///
  /// Shared by the evaluator and the compiler so that both agree.
  static bool powerUsesLog(RationalValue base, double exponent) {
    if (base.isZero) return false;
    if (_outsideDoubleRange(base)) return true;
    if (!(exponent.abs() >= logPowerExponent)) return false;
    if (base.num.abs() == base.den) return false;
    final a = base.toDouble.abs();
    return a > 0.5 && a < 2;
  }

  /// Natural logarithm of a positive value. Exact values outside the
  /// double range go through ln(numerator) − ln(denominator).
  ///
  /// Exact values near 1 use ln(1 + t) with the exactly computed
  /// t = (numerator − denominator)/denominator, so ln(1 + 1e-10) keeps
  /// its digits and ln(1 + 1e-20) is not 0.
  static double ln(Value v) {
    final x = v.toDouble;
    if (v is! RationalValue) return math.log(x);
    if (x > 0.5 && x < 2) {
      return RealMath.log1p(RationalValue(v.num - v.den, v.den).toDouble);
    }
    if (!_outsideDoubleRange(v)) return math.log(x);
    return _lnBig(v.num) - _lnBig(v.den);
  }

  /// ln of a positive integer: shift to 53 bits, add k·ln 2.
  static double _lnBig(BigInt n) {
    final k = n.bitLength > 53 ? n.bitLength - 53 : 0;
    return math.log((n >> k).toDouble()) + k * math.ln2;
  }

  /// |b|^e for an exact base through its exact logarithm:
  /// exp(e · ln|b|). [negate] flips the sign.
  static Result<Value, MathError> _powViaLog(
    RationalValue b,
    double e, {
    EditorPath? at,
    bool negate = false,
  }) {
    final r = math.exp(e * ln(b.abs));
    if (r.isNaN || !r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(negate ? -r : r));
  }

  static Result<Value, MathError> _powRational(
    RationalValue b,
    RationalValue e, {
    EditorPath? at,
    required String fn,
  }) {
    if (b.num == BigInt.one && b.den == BigInt.one) {
      return Ok(b); // 1^e = 1, regardless of the size of e
    }
    if (e.isInteger) {
      if (b.isZero) {
        if (e.isZero) return Ok(RationalValue.fromInt(1)); // 0^0 = 1
        if (e.isNegative) return Err(DivisionByZero(at: at));
        return Ok(RationalValue.fromInt(0));
      }
      if (b.num == -BigInt.one && b.den == BigInt.one) {
        return Ok(RationalValue.fromInt(e.num.isEven ? 1 : -1));
      }
      // Exact as long as the result fits the bit limit: |b|^n has at
      // least (bitLength−1)·|n| bits in the numerator or denominator.
      // b is neither 0 nor ±1 here, so one of the two factors is ≥ 1 and
      // an exponent above maxBits can never fit; everything else is
      // decided by the estimate, not by the size of the exponent alone
      // ((1/3)^1025 is exact, not an underflow to 0).
      if (e.num.abs() > BigInt.from(maxBits)) {
        return _powOddRoot(b, e, at: at, fn: fn);
      }
      final n = e.num.toInt();
      final an = n.abs();
      if ((b.num.abs().bitLength - 1) * an > maxBits ||
          (b.den.bitLength - 1) * an > maxBits) {
        return _powOddRoot(b, e, at: at, fn: fn);
      }
      final r = n >= 0
          ? RationalValue(b.num.pow(n), b.den.pow(n))
          : RationalValue(b.den.pow(-n), b.num.pow(-n));
      return checked(r, at: at);
    }
    // Non-integer exponent p/q (reduced, q > 1).
    if (e.num.bitLength > 12 ||
        e.den.bitLength > 12 ||
        e.den.toInt() > 64 ||
        b.num.bitLength * e.num.abs().toInt() > 65536 ||
        b.den.bitLength * e.num.abs().toInt() > 65536) {
      return _powOddRoot(b, e, at: at, fn: fn);
    }
    var base = b;
    var en = e.num.toInt();
    final ed = e.den.toInt();
    if (en < 0) {
      if (base.isZero) return Err(DivisionByZero(at: at));
      base = base.reciprocal;
      en = -en;
    }
    if (base.isZero) return Ok(RationalValue.fromInt(0));
    final rn = Rational.exactKthRoot(base.num.pow(en), ed);
    final rd = Rational.exactKthRoot(base.den.pow(en), ed);
    if (rn != null && rd != null) {
      return checked(RationalValue(rn, rd), at: at);
    }
    return _powOddRoot(b, e, at: at, fn: fn);
  }

  /// Approximate power with a rational exponent p/q (q = 1 for an
  /// integer): for a negative base and odd q the real root is defined,
  /// b^(p/q) = (−1)^p · |b|^(p/q) (e.g. ³√−9 ≈ −2.08).
  ///
  /// An exact base goes through its exact logarithm where that is the
  /// accurate route (see [powerUsesLog]).
  static Result<Value, MathError> _powOddRoot(
    Value b,
    RationalValue e, {
    EditorPath? at,
    required String fn,
  }) {
    final exponent = e.toDouble;
    if (b is RationalValue && powerUsesLog(b, exponent)) {
      if (b.isNegative && e.den.isEven) {
        return Err(DomainError(at: at, fn: fn));
      }
      return _powViaLog(
        b,
        exponent,
        at: at,
        negate: b.isNegative && e.num.isOdd,
      );
    }
    final x = b.toDouble;
    if (x < 0 && e.den.isOdd) {
      final r = _powDouble(-x, exponent, at: at, fn: fn);
      if (e.num.isEven) return r;
      return r.map(negate);
    }
    return _powDouble(x, exponent, at: at, fn: fn);
  }

  static Result<Value, MathError> _powDouble(
    double b,
    double e, {
    EditorPath? at,
    required String fn,
  }) {
    if (b == 0 && e < 0) return Err(DivisionByZero(at: at));
    final r = math.pow(b, e).toDouble();
    if (r.isNaN) return Err(DomainError(at: at, fn: fn));
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  /// Factorial: exact for integers 0…1000, otherwise error/overflow.
  static Result<Value, MathError> factorial(Value v, {EditorPath? at}) {
    final n = asBigInt(v);
    if (n == null || n.isNegative) {
      return Err(InvalidArgument(at: at, fn: '!', reason: 'integer'));
    }
    // 171! is the f64 maximum; beyond 1000! overflow is certain. A huge
    // integer is too large, not "not an integer".
    if (n > BigInt.from(1000)) return Err(OverflowError(at: at));
    return Ok(RationalValue(Rational.factorial(n.toInt()), BigInt.one));
  }

  /// Absolute value (preserves exactness).
  static Value absOf(Value v) =>
      v is RationalValue ? v.abs : RealValue((v as RealValue).v.abs());

  /// Floor (exact on rationals).
  static Value floorOf(Value v) {
    if (v is RationalValue) {
      return RationalValue(Rational.floorDiv(v.num, v.den), BigInt.one);
    }
    return RealValue((v as RealValue).v.floorToDouble());
  }

  /// Ceiling (exact on rationals).
  static Value ceilOf(Value v) {
    if (v is RationalValue) {
      return RationalValue(Rational.ceilDiv(v.num, v.den), BigInt.one);
    }
    return RealValue((v as RealValue).v.ceilToDouble());
  }

  /// Round (half away from zero).
  static Value roundOf(Value v) {
    if (v is RationalValue) {
      final t = v.num.abs() * BigInt.two + v.den;
      final q = t ~/ (v.den * BigInt.two);
      return RationalValue(v.isNegative ? -q : q, BigInt.one);
    }
    // roundToDouble rounds half away from zero without the +0.5 error
    // (0.49999999999999994 + 0.5 would give 1).
    return RealValue((v as RealValue).v.roundToDouble());
  }

  /// Comparison: exact for two rationals, otherwise via `double`.
  /// On a tie the exact value is preferred.
  static int compare(Value a, Value b) {
    if (a is RationalValue && b is RationalValue) {
      return (a.num * b.den).compareTo(b.num * a.den);
    }
    final x = a.toDouble;
    final y = b.toDouble;
    if (x == y) {
      if (a is RationalValue && b is! RationalValue) return -1;
      if (b is RationalValue && a is! RationalValue) return 1;
      return 0;
    }
    return x.compareTo(y);
  }

  /// Minimum (returns the exact value on a tie).
  static Value minOf(Value a, Value b) =>
      _exactTie(a, b) ?? (compare(a, b) <= 0 ? a : b);

  /// Maximum (returns the exact value on a tie).
  static Value maxOf(Value a, Value b) =>
      _exactTie(a, b) ?? (compare(a, b) >= 0 ? a : b);

  /// On a tie between an exact and an approximate value the exact one,
  /// otherwise `null` ([compare] ranks the exact value on a tie, which
  /// works in opposite directions for min and max).
  static Value? _exactTie(Value a, Value b) {
    if ((a is RationalValue) == (b is RationalValue)) return null;
    if (a.toDouble != b.toDouble) return null;
    return a is RationalValue ? a : b;
  }

  /// Integer quotient `⌊a / b⌋`, matching [mod]:
  /// `a = b · div(a, b) + mod(a, b)`.
  static Result<Value, MathError> intDiv(Value a, Value b, {EditorPath? at}) {
    if (b.isZero) return Err(DivisionByZero(at: at));
    if (a is RationalValue && b is RationalValue) {
      final q = Rational.floorDiv(a.num * b.den, a.den * b.num);
      return checked(RationalValue(q, BigInt.one), at: at);
    }
    final q = (a.toDouble / b.toDouble).floorToDouble();
    if (!q.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(q));
  }

  /// Floored modulo (the result has the sign of the divisor).
  static Result<Value, MathError> mod(Value a, Value b, {EditorPath? at}) {
    if (b.isZero) return Err(DivisionByZero(at: at));
    if (a is RationalValue && b is RationalValue) {
      final q = Rational.floorDiv(a.num * b.den, a.den * b.num);
      final r = RationalValue(
        a.num * b.den - q * a.den * b.num,
        a.den * b.den.abs(),
      );
      return checked(r, at: at);
    }
    final r = flooredMod(a.toDouble, b.toDouble);
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  /// Modulo on `double` with the sign of the divisor (like the exact
  /// path); Dart's `%` in contrast always returns a result ≥ 0.
  static double flooredMod(double a, double b) {
    var r = a % b;
    if (b < 0 && r != 0) r += b;
    return r;
  }

  /// Integer value of [v] as a [BigInt] or `null` if [v] is not an
  /// integer (without the 2^30 limit of [asInt]; approximations only
  /// while they are exactly integral as a double).
  static BigInt? asBigInt(Value v) {
    if (v is RationalValue) return v.isInteger ? v.num : null;
    final d = (v as RealValue).v;
    if (d != d.roundToDouble() || d.abs() > 9007199254740992.0) return null;
    return BigInt.from(d);
  }

  /// Greatest common divisor (integers only).
  static Result<Value, MathError> gcd(Value a, Value b, {EditorPath? at}) {
    final x = asBigInt(a);
    final y = asBigInt(b);
    if (x == null || y == null) {
      return Err(InvalidArgument(at: at, fn: 'gcd', reason: 'integer'));
    }
    return Ok(RationalValue(x.gcd(y), BigInt.one));
  }

  /// Least common multiple (integers only).
  static Result<Value, MathError> lcm(Value a, Value b, {EditorPath? at}) {
    final x = asBigInt(a);
    final y = asBigInt(b);
    if (x == null || y == null) {
      return Err(InvalidArgument(at: at, fn: 'lcm', reason: 'integer'));
    }
    if (x == BigInt.zero || y == BigInt.zero) {
      return Ok(RationalValue.fromInt(0));
    }
    final r = (x * y).abs() ~/ x.gcd(y);
    return checked(RationalValue(r, BigInt.one), at: at);
  }

  /// Binomial coefficient (integers, 0 ≤ k ≤ n).
  ///
  /// n may be any integer; only min(k, n−k) is bounded by
  /// [maxCombinLoop].
  static Result<Value, MathError> nCr(Value nV, Value kV, {EditorPath? at}) {
    final n = asBigInt(nV);
    final k = asBigInt(kV);
    if (n == null || k == null) {
      return Err(InvalidArgument(at: at, fn: 'nCr', reason: 'integer'));
    }
    if (k.isNegative || n.isNegative) {
      return Err(InvalidArgument(at: at, fn: 'nCr', reason: 'range'));
    }
    if (k > n) {
      return Err(InvalidArgument(at: at, fn: 'nCr', reason: 'order'));
    }
    final small = k > n - k ? n - k : k;
    if (small > BigInt.from(maxCombinLoop)) return Err(OverflowError(at: at));
    final kk = small.toInt();
    // Estimate the size up front: log2 C(n,k) = Σ log2((n−kk+i)/i).
    final nD = n.toDouble();
    var bits = 0.0;
    for (var i = 1; i <= kk; i++) {
      bits += math.log((nD - kk + i) / i);
    }
    if (!(bits / math.ln2 <= maxBits + 1)) return Err(OverflowError(at: at));
    final start = n - small;
    var result = BigInt.one;
    for (var i = 1; i <= kk; i++) {
      result = result * (start + BigInt.from(i)) ~/ BigInt.from(i);
    }
    return checked(RationalValue(result, BigInt.one), at: at);
  }

  /// Permutations n!/(n−k)! (integers, 0 ≤ k ≤ n).
  ///
  /// n may be any integer; k is bounded by [maxCombinLoop].
  static Result<Value, MathError> nPr(Value nV, Value kV, {EditorPath? at}) {
    final n = asBigInt(nV);
    final k = asBigInt(kV);
    if (n == null || k == null) {
      return Err(InvalidArgument(at: at, fn: 'nPr', reason: 'integer'));
    }
    if (k.isNegative || n.isNegative) {
      return Err(InvalidArgument(at: at, fn: 'nPr', reason: 'range'));
    }
    if (k > n) {
      return Err(InvalidArgument(at: at, fn: 'nPr', reason: 'order'));
    }
    if (k > BigInt.from(maxCombinLoop)) return Err(OverflowError(at: at));
    final kk = k.toInt();
    // Estimate the size up front: log2 n!/(n−k)! = Σ log2(n−i).
    final nD = n.toDouble();
    var bits = 0.0;
    for (var i = 0; i < kk; i++) {
      bits += math.log(nD - i);
    }
    if (!(bits / math.ln2 <= maxBits + 1)) return Err(OverflowError(at: at));
    var result = BigInt.one;
    for (var i = 0; i < kk; i++) {
      result *= n - BigInt.from(i);
    }
    return checked(RationalValue(result, BigInt.one), at: at);
  }

  /// Percent value b% = b/100 (preserves exactness within the bit limit).
  static Result<Value, MathError> percent(Value v, {EditorPath? at}) =>
      v is RationalValue
      ? checked(RationalValue(v.num, v.den * BigInt.from(100)), at: at)
      : Ok(RealValue((v as RealValue).v / 100));
}
