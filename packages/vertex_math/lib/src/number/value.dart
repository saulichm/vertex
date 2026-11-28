import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'rational.dart';

/// Mathematical value: exactly rational or real (double).
///
/// [RationalValue] is exact (`=`), [RealValue] is an approximation (`≈`).
@immutable
sealed class Value {
  const Value();

  /// Floating point approximation of the value.
  double get toDouble;

  /// `true` for an exact or approximate zero.
  bool get isZero;
}

/// Exact rational number (reduced, denominator > 0).
@immutable
final class RationalValue extends Value {
  /// Creates [numerator]/[denominator], reduced and normalized.
  ///
  /// A denominator of 0 is a programming error (division by zero is
  /// returned as [DivisionByZero] in [ValueOps]).
  factory RationalValue(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) {
      throw ArgumentError('Denominator must not be zero.', 'denominator');
    }
    var num = numerator;
    var den = denominator;
    if (den.isNegative) {
      num = -num;
      den = -den;
    }
    if (num == BigInt.zero) {
      return RationalValue._(BigInt.zero, BigInt.one);
    }
    final g = num.abs().gcd(den);
    if (g != BigInt.one) {
      num ~/= g;
      den ~/= g;
    }
    return RationalValue._(num, den);
  }

  const RationalValue._(this.num, this.den);

  /// Creates an integer.
  factory RationalValue.fromInt(int value) =>
      RationalValue(BigInt.from(value), BigInt.one);

  static final _literal = RegExp(
    r'^([+\-−]?)(\d*)(?:[.,](\d*))?(?:[eE]([+\-]?\d+))?$',
  );

  /// Parses a number literal: `2`, `-2.5`, `1.5E3`, `1E-7`, `.5`, `5.`.
  ///
  /// An optional sign (`+`, `-`, `−`), decimal digits with at most one
  /// decimal separator (`.` or `,`) and an optional exponent; at least
  /// one digit. Anything else throws a [FormatException]: no second sign,
  /// no radix prefix, no inner whitespace. Exponents beyond the size
  /// limit are clamped ([Rational.clampDecimalExponent]), so a huge
  /// exponent never computes a huge power of ten.
  factory RationalValue.parse(String literal) {
    final m = _literal.firstMatch(literal.trim());
    final intPart = m?.group(2) ?? '';
    final fracPart = m?.group(3) ?? '';
    if (m == null || (intPart.isEmpty && fracPart.isEmpty)) {
      throw FormatException('Invalid number literal.', literal);
    }
    final digits = BigInt.parse('$intPart$fracPart');
    var num = m.group(1) == '-' || m.group(1) == '−' ? -digits : digits;
    var den = BigInt.one;
    final exp = BigInt.parse(m.group(4) ?? '0') - BigInt.from(fracPart.length);
    final shift = Rational.clampDecimalExponent(exp, digits, BigInt.one);
    if (shift >= 0) {
      num *= Rational.pow10(shift);
    } else {
      den = Rational.pow10(-shift);
    }
    return RationalValue(num, den);
  }

  /// Numerator (can be negative).
  final BigInt num;

  /// Denominator (always > 0, coprime to the numerator).
  final BigInt den;

  /// `true` for integers.
  bool get isInteger => den == BigInt.one;

  /// `true` for negative values.
  bool get isNegative => num.isNegative;

  /// Sign: -1, 0 or 1.
  int get sign => num.sign;

  /// Absolute value.
  RationalValue get abs => isNegative ? RationalValue._(-num, den) : this;

  /// Reciprocal. Zero has no reciprocal ([StateError]).
  RationalValue get reciprocal {
    if (num == BigInt.zero) {
      throw StateError('Reciprocal of zero.');
    }
    return RationalValue(den, num);
  }

  @override
  double get toDouble => quotientToDouble(num, den);

  /// Quotient [n]/[d] as a correctly rounded `double` ([d] > 0), even
  /// if numerator or denominator alone exceeds the double range, and
  /// also in the subnormal range.
  ///
  /// Scales to a quotient q with a good 64 bits plus a sticky bit, rounds
  /// it once (half to even) to the number of bits the result can hold (53,
  /// fewer for subnormals) and scales the power of two back, which is
  /// then exact.
  static double quotientToDouble(BigInt n, BigInt d) {
    if (n == BigInt.zero) return 0;
    final a = n.abs();
    final k = a.bitLength - d.bitLength - 64;
    final q0 = k >= 0 ? a ~/ (d << k) : (a << -k) ~/ d;
    final exact = k >= 0 ? q0 * (d << k) == a : q0 * d == (a << -k);
    final q = exact ? q0 : q0 | BigInt.one;
    // Value = q · 2^k with the leading bit at 2^top. A double holds the
    // bits down to 2^(top−52), but never below 2^−1074.
    final top = k + q.bitLength - 1;
    final lowest = top - 52 < -1074 ? -1074 : top - 52;
    final drop = lowest - k;
    var m = q;
    var e = k;
    if (drop > 0) {
      if (drop > q.bitLength + 1) return n.isNegative ? -0.0 : 0.0;
      m = q >> drop;
      final rest = q - (m << drop);
      final half = BigInt.one << (drop - 1);
      if (rest > half || (rest == half && m.isOdd)) m += BigInt.one;
      e = lowest;
    }
    var r = m.toDouble();
    while (e > 0 && r.isFinite) {
      final step = e > 1000 ? 1000 : e;
      r *= math.pow(2.0, step);
      e -= step;
    }
    while (e < 0 && r != 0) {
      final step = e < -1000 ? 1000 : -e;
      r /= math.pow(2.0, step);
      e += step;
    }
    return n.isNegative ? -r : r;
  }

  @override
  bool get isZero => num == BigInt.zero;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RationalValue && other.num == num && other.den == den);

  @override
  int get hashCode => Object.hash(num, den);

  @override
  String toString() => isInteger ? '$num' : '$num/$den';
}

/// Real number as a `double` approximation (always `≈`, never exact).
///
/// Never contains NaN or infinity: the evaluator converts such results
/// into errors (concept 10.4).
@immutable
final class RealValue extends Value {
  /// Creates an approximate value. [v] must be finite.
  RealValue(this.v) : assert(v.isFinite, 'RealValue must be finite: $v');

  /// The approximate value.
  final double v;

  @override
  double get toDouble => v;

  @override
  bool get isZero => v == 0.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is RealValue && other.v == v);

  @override
  int get hashCode => v.hashCode;

  @override
  String toString() => '≈$v';
}
