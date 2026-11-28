import 'dart:math' as math;

import 'rational.dart';
import 'value.dart';

/// Exact trigonometry and snapping rules (concept 10.4).
abstract final class TrigExact {
  static final _half = RationalValue(BigInt.one, BigInt.two);
  static final _negHalf = RationalValue(-BigInt.one, BigInt.two);
  static final _zero = RationalValue.fromInt(0);
  static final _one = RationalValue.fromInt(1);
  static final _negOne = RationalValue.fromInt(-1);

  static final _sinTable = <int, RationalValue>{
    0: _zero,
    30: _half,
    90: _one,
    150: _half,
    180: _zero,
    210: _negHalf,
    270: _negOne,
    330: _negHalf,
  };

  static final _cosTable = <int, RationalValue>{
    0: _one,
    60: _half,
    90: _zero,
    120: _negHalf,
    180: _negOne,
    240: _negHalf,
    270: _zero,
    300: _half,
  };

  static final _tanTable = <int, RationalValue>{
    0: _zero,
    45: _one,
    135: _negOne,
    180: _zero,
    225: _one,
    315: _negOne,
  };

  /// Degrees reduced to [0, 360) (Euclidean, exact).
  static RationalValue mod360(RationalValue degrees) {
    final q = Rational.floorDiv(degrees.num, degrees.den * BigInt.from(360));
    return RationalValue(
      degrees.num - q * BigInt.from(360) * degrees.den,
      degrees.den,
    );
  }

  static RationalValue? _lookup(
    RationalValue degrees,
    Map<int, RationalValue> table,
  ) {
    final r = mod360(degrees);
    if (!r.isInteger) return null;
    return table[r.num.toInt()];
  }

  /// Exact sine in DEG mode or `null` (then compute a `double`).
  static RationalValue? sinDeg(RationalValue degrees) =>
      _lookup(degrees, _sinTable);

  /// Exact cosine in DEG mode or `null` (then compute a `double`).
  static RationalValue? cosDeg(RationalValue degrees) =>
      _lookup(degrees, _cosTable);

  /// Exact tangent in DEG mode or `null` (then compute a `double`).
  ///
  /// [isTanUndefinedDeg] reports poles (90° + k·180°).
  static RationalValue? tanDeg(RationalValue degrees) =>
      _lookup(degrees, _tanTable);

  /// `true` at 90° + k·180° (tangent not defined).
  static bool isTanUndefinedDeg(RationalValue degrees) {
    final r = mod360(degrees);
    return r.isInteger &&
        (r.num == BigInt.from(90) || r.num == BigInt.from(270));
  }

  /// RAD snap threshold for a result at the argument [x], 0 = no snap.
  ///
  /// A result may be replaced by 0 only if it is no larger than the
  /// rounding error of the argument itself can explain: about 4 ulp of
  /// [x], at least 1e-15, at most 1e-9. Arguments with |x| < 1 are never
  /// snapped: there sin x ≈ tan x ≈ x, so a tiny result is the true value
  /// (sin 1e-16 = 1e-16), and cos has no zero.
  static double radSnapThreshold(double x) {
    final a = x.abs();
    if (!(a >= 1)) return 0;
    final t = 4 * 2.220446049250313e-16 * a;
    return t < 1e-15 ? 1e-15 : (t > 1e-9 ? 1e-9 : t);
  }

  /// RAD snap: `true` if the sin/cos/tan result [r] at [x] counts as 0
  /// (see [radSnapThreshold]).
  static bool isRadTrigZero(double r, double x) =>
      r.abs() < radSnapThreshold(x);

  /// RAD tan pole: the cosine [cos] at [x] counts as 0.
  static bool isRadTanPole(double cos, double x) => isRadTrigZero(cos, x);

  /// Exact results of the inverse functions in degrees by twice the
  /// argument (−2…2 for asin/acos, ±2 for atan of ±1).
  static const _asinDegrees = {-2: -90, -1: -30, 0: 0, 1: 30, 2: 90};
  static const _acosDegrees = {-2: 180, -1: 120, 0: 90, 1: 60, 2: 0};
  static const _atanDegrees = {-2: -45, 0: 0, 2: 45};

  /// Twice [x] as an integer if it is one of −2…2, otherwise `null`.
  static int? _doubled(RationalValue x) {
    final d = RationalValue(x.num * BigInt.two, x.den);
    if (!d.isInteger || d.num.abs() > BigInt.two) return null;
    return d.num.toInt();
  }

  static RationalValue? _inverseExact(
    RationalValue x,
    Map<int, int> degreesTable,
    bool degrees,
  ) {
    final d = _doubled(x);
    final angle = d == null ? null : degreesTable[d];
    if (angle == null) return null;
    // In radians only the angle 0 is rational.
    if (!degrees && angle != 0) return null;
    return RationalValue.fromInt(angle);
  }

  /// Exact arcsine of an exact argument, or `null` (then compute a
  /// `double`): in degrees for 0, ±1/2, ±1, in radians for 0.
  static RationalValue? asinExact(RationalValue x, {required bool degrees}) =>
      _inverseExact(x, _asinDegrees, degrees);

  /// Exact arccosine of an exact argument, or `null`: in degrees for
  /// 0, ±1/2, ±1, in radians for 1.
  static RationalValue? acosExact(RationalValue x, {required bool degrees}) =>
      _inverseExact(x, _acosDegrees, degrees);

  /// Exact arctangent of an exact argument, or `null`: in degrees for
  /// 0, ±1, in radians for 0.
  static RationalValue? atanExact(RationalValue x, {required bool degrees}) =>
      _inverseExact(x, _atanDegrees, degrees);

  /// Degrees of the angle [radians] returned by an inverse function for
  /// an approximate argument.
  ///
  /// Closer than 1e-12 to a non-zero integer the result is that integer:
  /// the difference is rounding noise of the conversion
  /// (asin(√3/2) = 60, not 60.00000000000001). The value stays an
  /// approximation. Never rounds to 0: a tiny angle is the true result
  /// of a tiny argument (atan 1e-14 ≈ 5.7e-13°).
  static double radiansToDegrees(double radians) {
    final degrees = radians * 180 / math.pi;
    if (!degrees.isFinite) return degrees;
    final rounded = degrees.roundToDouble();
    if (rounded == 0) return degrees;
    return (degrees - rounded).abs() < 1e-12 ? rounded : degrees;
  }

  // ------------------------------------------------ double kernels ---
  //
  // Shared by the evaluator (approximate arguments) and the compiler, so
  // that calculator, table and graph agree.

  static const double _degToRad = math.pi / 180;

  /// Splits [reduced] (|reduced| < 360) into the nearest quadrant axis
  /// k·90° (k mod 4) and the offset from it (|offset| ≤ 45). The
  /// subtraction is exact in floating point.
  static (int, double) _quadrant(double reduced) {
    final k = (reduced / 90).roundToDouble();
    return (k.toInt() % 4, reduced - 90 * k);
  }

  /// Like [_quadrant] for an exact angle: the offset is computed exactly
  /// before it becomes a double, so the result keeps its digits even right
  /// next to a zero or a pole (tan 90.00000000001°).
  static (int, double) _quadrantExact(RationalValue degrees) {
    final r = mod360(degrees);
    final k = Rational.floorDiv(
      r.num * BigInt.two + r.den * BigInt.from(90),
      r.den * BigInt.from(180),
    );
    final offset = RationalValue(r.num - k * BigInt.from(90) * r.den, r.den);
    return (k.toInt() % 4, offset.toDouble);
  }

  static double _sinAt(int quadrant, double offset) {
    // The ±1/2 of the 30° grid (sin 30°, sin 150°, …) are exact.
    if (quadrant.isEven && (offset == 30 || offset == -30)) {
      return (offset > 0) == (quadrant == 0) ? 0.5 : -0.5;
    }
    return _sinRaw(quadrant, offset);
  }

  static double _sinRaw(int quadrant, double offset) {
    final t = offset * _degToRad;
    return switch (quadrant) {
      0 => math.sin(t),
      1 => math.cos(t),
      2 => -math.sin(t),
      _ => -math.cos(t),
    };
  }

  static double _tanAt(int quadrant, double offset) {
    if (offset == 0) return quadrant.isOdd ? double.nan : 0.0;
    if (offset == 45) return quadrant.isOdd ? -1.0 : 1.0;
    if (offset == -45) return quadrant.isOdd ? 1.0 : -1.0;
    final t = math.tan(offset * _degToRad);
    return quadrant.isOdd ? -1 / t : t;
  }

  /// Sine of an angle in degrees.
  ///
  /// The angle is reduced mod 360 first (exact in floating point) and
  /// evaluated relative to the nearest multiple of 90°, so multiples of
  /// 90° give exact values instead of rounding noise (sin 180° = 0, not
  /// 1.2e-16); so do the ±1/2 of the 30° grid. NaN for a non-finite angle.
  static double sinDegrees(double degrees) {
    if (!degrees.isFinite) return double.nan;
    final (quadrant, offset) = _quadrant(degrees.remainder(360));
    return _sinAt(quadrant, offset);
  }

  /// Cosine of an angle in degrees (see [sinDegrees]).
  static double cosDegrees(double degrees) {
    if (!degrees.isFinite) return double.nan;
    final (quadrant, offset) = _quadrant(degrees.remainder(360));
    return _sinAt((quadrant + 1) % 4, offset);
  }

  /// Tangent of an angle in degrees (see [sinDegrees]); NaN at the poles
  /// 90° + k·180°.
  static double tanDegrees(double degrees) {
    if (!degrees.isFinite) return double.nan;
    final (quadrant, offset) = _quadrant(degrees.remainder(360));
    return _tanAt(quadrant, offset);
  }

  /// Sine of an exact angle in degrees (reduced exactly, any size).
  static double sinDegreesOf(RationalValue degrees) {
    final (quadrant, offset) = _quadrantExact(degrees);
    return _sinAt(quadrant, offset);
  }

  /// Cosine of an exact angle in degrees (reduced exactly, any size).
  static double cosDegreesOf(RationalValue degrees) {
    final (quadrant, offset) = _quadrantExact(degrees);
    return _sinAt((quadrant + 1) % 4, offset);
  }

  /// Tangent of an exact angle in degrees; NaN at the poles.
  static double tanDegreesOf(RationalValue degrees) {
    final (quadrant, offset) = _quadrantExact(degrees);
    return _tanAt(quadrant, offset);
  }

  /// Sine of an angle in radians with the RAD snap (see [radSnapThreshold]).
  /// NaN for a non-finite angle.
  static double sinRadians(double x) {
    if (!x.isFinite) return double.nan;
    final r = math.sin(x);
    return isRadTrigZero(r, x) ? 0.0 : r;
  }

  /// Cosine of an angle in radians with the RAD snap.
  static double cosRadians(double x) {
    if (!x.isFinite) return double.nan;
    final r = math.cos(x);
    return isRadTrigZero(r, x) ? 0.0 : r;
  }

  /// Tangent of an angle in radians with the RAD snap; NaN at a pole
  /// (see [isRadTanPole]).
  static double tanRadians(double x) {
    if (!x.isFinite) return double.nan;
    if (isRadTanPole(math.cos(x), x)) return double.nan;
    final r = math.tan(x);
    return isRadTrigZero(r, x) ? 0.0 : r;
  }
}
