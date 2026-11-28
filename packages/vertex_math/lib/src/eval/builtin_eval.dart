import 'dart:math' as math;

import '../foundation/errors.dart';
import '../foundation/path.dart';
import '../foundation/result.dart';
import '../number/format.dart';
import '../number/ops.dart';
import '../number/real_math.dart';
import '../number/trig_exact.dart';
import '../number/value.dart';
import 'environment.dart';

/// Value-based evaluation: exact arithmetic, errors as [MathError].
typedef EvalValueFn = Result<Value, MathError> Function(
  List<Value> args,
  AngleMode mode,
  EditorPath? at,
  math.Random random,
);

/// Double-based evaluation for the compiler, one signature per arity so
/// that a compiled call passes its arguments directly and allocates
/// nothing. NaN for gaps in the domain, no exceptions.
typedef EvalDouble0Fn = double Function(math.Random random);

/// See [EvalDouble0Fn]; the angle mode only matters for trigonometry.
typedef EvalDouble1Fn = double Function(double x, AngleMode mode);

/// See [EvalDouble0Fn].
typedef EvalDouble2Fn = double Function(double a, double b);

enum _Trig { sin, cos, tan }

enum _Hyper { sinh, cosh, tanh }

/// Evaluation of the builtin functions, keyed by the ID of their
/// registry entry (`Builtins`, concept 10.7).
///
/// Every function has a value-based evaluation ([value]) and a
/// double-based one for the compiler, in the map of its arity
/// ([double0], [double1], [double2]). Structural builtins (`sqrt`,
/// `root`) are evaluated by the evaluator and the compiler themselves.
abstract final class BuiltinEval {
  /// Value-based evaluation by builtin ID.
  static final Map<String, EvalValueFn> value = {
    'sin': (a, m, at, _) => _trig(_Trig.sin, a[0], m, at),
    'cos': (a, m, at, _) => _trig(_Trig.cos, a[0], m, at),
    'tan': (a, m, at, _) => _trig(_Trig.tan, a[0], m, at),
    'asin': (a, m, at, _) => _invTrig(_Trig.sin, a[0], m, at),
    'acos': (a, m, at, _) => _invTrig(_Trig.cos, a[0], m, at),
    'atan': (a, m, at, _) => _invTrig(_Trig.tan, a[0], m, at),
    'sinh': (a, _, at, _) => _hyper(_Hyper.sinh, a[0], at),
    'cosh': (a, _, at, _) => _hyper(_Hyper.cosh, a[0], at),
    'tanh': (a, _, at, _) => _hyper(_Hyper.tanh, a[0], at),
    'asinh': (a, _, at, _) => _asinh(a[0], at),
    'acosh': (a, _, at, _) => _acosh(a[0], at),
    'atanh': (a, _, at, _) => _atanh(a[0], at),
    'ln': (a, _, at, _) => _ln(a[0], at),
    'log': (a, _, at, _) => _log(a[0], at),
    'log_base': (a, _, at, _) => _logBase(a[0], a[1], at),
    'abs': (a, _, _, _) => Ok(ValueOps.absOf(a[0])),
    'floor': (a, _, _, _) => Ok(ValueOps.floorOf(a[0])),
    'ceil': (a, _, _, _) => Ok(ValueOps.ceilOf(a[0])),
    'round': (a, _, _, _) => Ok(ValueOps.roundOf(a[0])),
    'mod': (a, _, at, _) => ValueOps.mod(a[0], a[1], at: at),
    'div': (a, _, at, _) => ValueOps.intDiv(a[0], a[1], at: at),
    'gcd': (a, _, at, _) => ValueOps.gcd(a[0], a[1], at: at),
    'lcm': (a, _, at, _) => ValueOps.lcm(a[0], a[1], at: at),
    'min': (a, _, _, _) => Ok(ValueOps.minOf(a[0], a[1])),
    'max': (a, _, _, _) => Ok(ValueOps.maxOf(a[0], a[1])),
    'nCr': (a, _, at, _) => ValueOps.nCr(a[0], a[1], at: at),
    'nPr': (a, _, at, _) => ValueOps.nPr(a[0], a[1], at: at),
    'rand': (_, _, _, random) => Ok(RealValue(random.nextDouble())),
  };

  /// Double-based evaluation of the builtins without arguments.
  static final Map<String, EvalDouble0Fn> double0 = {
    'rand': (random) => random.nextDouble(),
  };

  /// Double-based evaluation of the builtins with one argument.
  static final Map<String, EvalDouble1Fn> double1 = {
    'sin': (x, m) =>
        m == AngleMode.deg ? TrigExact.sinDegrees(x) : TrigExact.sinRadians(x),
    'cos': (x, m) =>
        m == AngleMode.deg ? TrigExact.cosDegrees(x) : TrigExact.cosRadians(x),
    'tan': (x, m) =>
        m == AngleMode.deg ? TrigExact.tanDegrees(x) : TrigExact.tanRadians(x),
    'asin': (x, m) => _angleOut(math.asin(_unitArg(x)), m),
    'acos': (x, m) => _angleOut(math.acos(_unitArg(x)), m),
    'atan': (x, m) => _angleOut(math.atan(x), m),
    'sinh': (x, _) => RealMath.sinh(x),
    'cosh': (x, _) => RealMath.cosh(x),
    'tanh': (x, _) => RealMath.tanh(x),
    'asinh': (x, _) => RealMath.asinh(x),
    'acosh': (x, _) => RealMath.acosh(x),
    'atanh': (x, _) => RealMath.atanh(x),
    'ln': (x, _) => x <= 0 ? double.nan : math.log(x),
    'log': (x, _) => x <= 0 ? double.nan : math.log(x) / math.ln10,
    'abs': (x, _) => x.abs(),
    'floor': (x, _) => x.floorToDouble(),
    'ceil': (x, _) => x.ceilToDouble(),
    'round': (x, _) => x.isFinite ? x.roundToDouble() : double.nan,
  };

  /// Double-based evaluation of the builtins with two arguments.
  static final Map<String, EvalDouble2Fn> double2 = {
    'log_base': (a, b) =>
        a <= 0 || a == 1 || b <= 0 ? double.nan : math.log(b) / math.log(a),
    'mod': (a, b) => b == 0 ? double.nan : ValueOps.flooredMod(a, b),
    'div': (a, b) => b == 0 ? double.nan : (a / b).floorToDouble(),
    'gcd': (a, b) => _intViaOps(a, b, ValueOps.gcd),
    'lcm': (a, b) => _intViaOps(a, b, ValueOps.lcm),
    'min': (a, b) => a.isNaN || b.isNaN ? double.nan : math.min(a, b),
    'max': (a, b) => a.isNaN || b.isNaN ? double.nan : math.max(a, b),
    'nCr': (a, b) => _intViaOps(a, b, ValueOps.nCr),
    'nPr': (a, b) => _intViaOps(a, b, ValueOps.nPr),
  };

  // ------------------------------------------------------- trigonometry ---

  static Result<Value, MathError> _trig(
    _Trig fn,
    Value v,
    AngleMode m,
    EditorPath? at,
  ) {
    if (m == AngleMode.deg) {
      if (v is RationalValue) {
        if (fn == _Trig.tan && TrigExact.isTanUndefinedDeg(v)) {
          return Err(
            UndefinedError(at: at, fn: fn.name, arg: '${_degDisplay(v)}°'),
          );
        }
        final exact = switch (fn) {
          _Trig.sin => TrigExact.sinDeg(v),
          _Trig.cos => TrigExact.cosDeg(v),
          _Trig.tan => TrigExact.tanDeg(v),
        };
        if (exact != null) return Ok(exact);
        // Exact arguments are reduced mod 360 exactly before the
        // conversion (concept 10.4), relative to the nearest multiple of
        // 90°: the result keeps its digits for huge angles and right next
        // to a zero or a pole. Poles themselves were handled above.
        final r = switch (fn) {
          _Trig.sin => TrigExact.sinDegreesOf(v),
          _Trig.cos => TrigExact.cosDegreesOf(v),
          _Trig.tan => TrigExact.tanDegreesOf(v),
        };
        // Closer to a pole than a double can tell (90 + 1e-400).
        if (!r.isFinite) return Err(OverflowError(at: at));
        return Ok(RealValue(r));
      }
      final degrees = v.toDouble;
      // An approximate argument within rounding distance of a pole counts
      // as the pole (90·π/π); exact arguments are only undefined exactly
      // at the pole.
      if (fn == _Trig.tan && degrees.abs() < 1e15) {
        final k = (degrees - 90) / 180;
        if ((k - k.roundToDouble()).abs() < 1e-12) {
          return Err(
            UndefinedError(
              at: at,
              fn: fn.name,
              arg: '${Formatter.formatDoubleSig(degrees, 6)}°',
            ),
          );
        }
      }
      final r = switch (fn) {
        _Trig.sin => TrigExact.sinDegrees(degrees),
        _Trig.cos => TrigExact.cosDegrees(degrees),
        _Trig.tan => TrigExact.tanDegrees(degrees),
      };
      if (!r.isFinite) return Err(OverflowError(at: at));
      return Ok(RealValue(r));
    }
    // The cosine of an exact 0 is exactly 1.
    if (fn == _Trig.cos && v is RationalValue && v.isZero) {
      return Ok(RationalValue.fromInt(1));
    }
    final x = v.toDouble;
    // Exact huge arguments (e.g. 1e400) are infinite as a double.
    if (!x.isFinite) return Err(OverflowError(at: at));
    final r = switch (fn) {
      _Trig.sin => TrigExact.sinRadians(x),
      _Trig.cos => TrigExact.cosRadians(x),
      _Trig.tan => TrigExact.tanRadians(x),
    };
    if (r.isNaN) {
      return Err(
        UndefinedError(
          at: at,
          fn: fn.name,
          arg: Formatter.formatDoubleSig(x, 6),
        ),
      );
    }
    if (!r.isFinite) return Err(OverflowError(at: at));
    // A snapped result is an exact zero (concept 10.4); so is the sine or
    // tangent of an exact 0. An underflowed tiny argument stays `≈ 0`.
    if (r == 0 && (x.abs() >= 1 || v.isZero)) {
      return Ok(RationalValue.fromInt(0));
    }
    return Ok(RealValue(r));
  }

  static String _degDisplay(RationalValue v) =>
      v.isInteger ? v.num.toString() : Formatter.formatDoubleSig(v.toDouble, 6);

  /// Tolerance for approximate asin/acos arguments just outside [−1, 1]
  /// (4 ulp of 1).
  static const double _domainSlack = 8.881784197001252e-16;

  /// Inverse of [fn] (`asin`, `acos`, `atan`).
  ///
  /// The result is exact only for an exact argument with an exact
  /// result ([TrigExact.asinExact] and its siblings); everything else
  /// is an approximation, however close it comes to a round angle.
  static Result<Value, MathError> _invTrig(
    _Trig fn,
    Value v,
    AngleMode m,
    EditorPath? at,
  ) {
    final name = 'a${fn.name}';
    final degrees = m == AngleMode.deg;
    var x = v.toDouble;
    if (v is RationalValue) {
      // Exact arguments are compared exactly.
      if (fn != _Trig.tan && v.num.abs() > v.den) {
        return Err(DomainError(at: at, fn: name));
      }
      final exact = switch (fn) {
        _Trig.sin => TrigExact.asinExact(v, degrees: degrees),
        _Trig.cos => TrigExact.acosExact(v, degrees: degrees),
        _Trig.tan => TrigExact.atanExact(v, degrees: degrees),
      };
      if (exact != null) return Ok(exact);
    } else if (fn != _Trig.tan && x.abs() > 1) {
      // An approximate argument a few ulp outside [−1, 1] is rounding
      // noise of the calculation before it (√0.5²·2 = 1.0000000000000002).
      if (x.abs() > 1 + _domainSlack) {
        return Err(DomainError(at: at, fn: name));
      }
      x = x < 0 ? -1 : 1;
    }
    final r = switch (fn) {
      _Trig.sin => math.asin(x),
      _Trig.cos => math.acos(x),
      _Trig.tan => math.atan(x),
    };
    if (!degrees) return Ok(RealValue(r));
    // An exact argument keeps the digits of its result; the result of
    // an approximate one is rounding noise next to a round angle.
    return Ok(
      RealValue(
        v is RationalValue ? r * 180 / math.pi : TrigExact.radiansToDegrees(r),
      ),
    );
  }

  /// Argument of asin/acos with the edge tolerance of the evaluator,
  /// NaN outside the domain.
  static double _unitArg(double x) {
    if (x.abs() <= 1) return x;
    if (!(x.abs() <= 1 + _domainSlack)) return double.nan;
    return x < 0 ? -1 : 1;
  }

  /// The angle [r] (radians) in the unit of [m], like the evaluator
  /// for approximate arguments.
  static double _angleOut(double r, AngleMode m) =>
      m == AngleMode.deg ? TrigExact.radiansToDegrees(r) : r;

  // --------------------------------------------------------- hyperbolic ---

  static Result<Value, MathError> _hyper(_Hyper fn, Value v, EditorPath? at) {
    if (v.isZero) {
      return Ok(RationalValue.fromInt(fn == _Hyper.cosh ? 1 : 0));
    }
    final x = v.toDouble;
    final r = switch (fn) {
      _Hyper.sinh => RealMath.sinh(x),
      _Hyper.cosh => RealMath.cosh(x),
      _Hyper.tanh => RealMath.tanh(x),
    };
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  static Result<Value, MathError> _asinh(Value v, EditorPath? at) {
    if (v.isZero) return Ok(RationalValue.fromInt(0));
    final x = v.toDouble;
    final double r;
    if (x.isFinite) {
      r = RealMath.asinh(x);
    } else {
      // Exact value beyond the double range: asinh x = ±(ln|x| + ln 2).
      final m = ValueOps.ln(ValueOps.absOf(v)) + math.ln2;
      r = x < 0 ? -m : m;
    }
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  static final _one = RationalValue.fromInt(1);

  static Result<Value, MathError> _acosh(Value v, EditorPath? at) {
    final double r;
    if (v is RationalValue) {
      // x − 1 is taken exactly, so values just above 1 keep their digits.
      final t = RationalValue(v.num - v.den, v.den);
      if (t.isNegative) return Err(DomainError(at: at, fn: 'acosh'));
      if (t.isZero) return Ok(RationalValue.fromInt(0));
      final td = t.toDouble;
      r = td.isFinite ? RealMath.acosh1p(td) : ValueOps.ln(v) + math.ln2;
    } else {
      final x = v.toDouble;
      if (x < 1) return Err(DomainError(at: at, fn: 'acosh'));
      if (x == 1) return Ok(RationalValue.fromInt(0));
      r = RealMath.acosh(x);
    }
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  static Result<Value, MathError> _atanh(Value v, EditorPath? at) {
    if (v.isZero) return Ok(RationalValue.fromInt(0));
    final x = v.toDouble;
    final double r;
    if (v is RationalValue) {
      if (ValueOps.compare(v.abs, _one) >= 0) {
        return Err(DomainError(at: at, fn: 'atanh'));
      }
      if (x.abs() < 0.5) {
        r = RealMath.atanh(x);
      } else {
        // Near ±1 the double of x would round onto the pole: take
        // (1+|x|)/(1−|x|) exactly.
        final n = v.num.abs();
        final m = 0.5 * ValueOps.ln(RationalValue(v.den + n, v.den - n));
        r = v.isNegative ? -m : m;
      }
    } else {
      if (x.abs() >= 1) return Err(DomainError(at: at, fn: 'atanh'));
      r = RealMath.atanh(x);
    }
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  // --------------------------------------------------------- logarithms ---

  static Result<Value, MathError> _ln(Value v, EditorPath? at) {
    if (!_isPositive(v)) return Err(DomainError(at: at, fn: 'ln'));
    if (_isOne(v)) return Ok(RationalValue.fromInt(0));
    final r = ValueOps.ln(v);
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  /// `true` for exactly 1. An exact value is compared exactly: 1 + 1e-20
  /// rounds to the double 1 but is not 1 (its logarithm is not 0).
  static bool _isOne(Value v) =>
      v is RationalValue ? v.num == v.den : (v as RealValue).v == 1;

  /// `true` for strictly positive values (sign based, so an exact value
  /// below the double range does not count as 0).
  static bool _isPositive(Value v) =>
      v is RationalValue ? v.sign > 0 : (v as RealValue).v > 0;

  static Result<Value, MathError> _log(Value v, EditorPath? at) {
    if (!_isPositive(v)) return Err(DomainError(at: at, fn: 'log'));
    if (_isOne(v)) return Ok(RationalValue.fromInt(0));
    if (v is RationalValue) {
      final k = _exactIntLog(RationalValue.fromInt(10), v);
      if (k != null) return Ok(RationalValue.fromInt(k));
    }
    final r = ValueOps.ln(v) / math.ln10;
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  static Result<Value, MathError> _logBase(
    Value base,
    Value arg,
    EditorPath? at,
  ) {
    if (!_isPositive(base) || _isOne(base) || !_isPositive(arg)) {
      return Err(DomainError(at: at, fn: 'log'));
    }
    if (_isOne(arg)) return Ok(RationalValue.fromInt(0));
    if (ValueOps.compare(base, arg) == 0) {
      return Ok(RationalValue.fromInt(1));
    }
    if (base is RationalValue && arg is RationalValue) {
      final k = _exactIntLog(base, arg);
      if (k != null) return Ok(RationalValue.fromInt(k));
    }
    final r = ValueOps.ln(arg) / ValueOps.ln(base);
    if (!r.isFinite) return Err(OverflowError(at: at));
    return Ok(RealValue(r));
  }

  /// Exact integer logarithm log_[base]([x]), or `null`.
  ///
  /// Only for positive rational arguments (base ≠ 1); only finds integer
  /// results (e.g. log₂8 = 3, log₁₀(1/100) = −2).
  ///
  /// A double estimate picks the only possible candidate k; base^k = x is
  /// then verified exactly once. Without a candidate no BigInt work
  /// happens at all, which keeps the live preview fast.
  static int? _exactIntLog(RationalValue base, RationalValue x) {
    if (x.isNegative ||
        x.isZero ||
        base.isNegative ||
        base.isZero ||
        (base.num == BigInt.one && base.den == BigInt.one)) {
      return null;
    }
    if (x.num == BigInt.one && x.den == BigInt.one) return 0;
    final estimate = ValueOps.ln(x) / ValueOps.ln(base);
    if (!estimate.isFinite) return null;
    final rounded = estimate.roundToDouble();
    final magnitude = rounded.abs();
    if (magnitude == 0) return null;
    if ((estimate - rounded).abs() > 1e-9 * magnitude) return null;
    // base^k has at least |k| bits in numerator or denominator, so a
    // larger |k| cannot produce x.
    final xBits = x.num.bitLength > x.den.bitLength
        ? x.num.bitLength
        : x.den.bitLength;
    if (magnitude > xBits) return null;
    final k = rounded.toInt();
    final n = k.abs();
    // Powers of a reduced fraction stay reduced: compare directly.
    final wantNum = k > 0 ? x.num : x.den;
    final wantDen = k > 0 ? x.den : x.num;
    if (base.num.pow(n) != wantNum || base.den.pow(n) != wantDen) return null;
    return k;
  }

  // ------------------------------------------------------------ integers ---

  static double _intViaOps(
    double a,
    double b,
    Result<Value, MathError> Function(Value, Value) op,
  ) {
    if (!a.isFinite || !b.isFinite) return double.nan;
    // Each operation checks integrality and range itself.
    return switch (op(RealValue(a), RealValue(b))) {
      Ok(:final value) => value.toDouble,
      Err() => double.nan,
    };
  }
}
