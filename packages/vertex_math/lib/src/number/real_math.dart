import 'dart:math' as math;

/// Double kernels that `dart:math` lacks: `expm1`, `log1p` and the
/// hyperbolic functions, accurate for small and large arguments.
///
/// Shared by the evaluator and the compiler so that both agree.
abstract final class RealMath {
  /// e^x − 1 without cancellation for small |x|.
  static double expm1(double x) {
    if (x.abs() < 1e-5) return x + x * x / 2 + x * x * x / 6;
    final u = math.exp(x);
    if (u == 1) return x;
    final um1 = u - 1;
    if (um1 == -1 || !u.isFinite) return um1;
    return um1 * x / math.log(u);
  }

  /// ln(1 + x) without cancellation for small |x| (x > −1).
  static double log1p(double x) {
    final u = 1 + x;
    if (u == 1) return x;
    if (!u.isFinite) return math.log(u);
    return math.log(u) * x / (u - 1);
  }

  /// Hyperbolic sine.
  static double sinh(double x) {
    final a = x.abs();
    final double r;
    if (a < 22) {
      final e = expm1(a);
      r = (e + e / (e + 1)) / 2;
    } else {
      // e^a / 2 without overflowing early (sinh 710 is still finite).
      r = math.exp(a - math.ln2);
    }
    return x < 0 ? -r : r;
  }

  /// Hyperbolic cosine.
  static double cosh(double x) {
    final a = x.abs();
    if (a < 22) return (math.exp(a) + math.exp(-a)) / 2;
    return math.exp(a - math.ln2);
  }

  /// Hyperbolic tangent.
  static double tanh(double x) {
    final a = x.abs();
    if (a.isNaN) return double.nan;
    if (a > 22) return x < 0 ? -1 : 1;
    final e = expm1(2 * a);
    final r = e / (e + 2);
    return x < 0 ? -r : r;
  }

  /// Inverse hyperbolic sine.
  static double asinh(double x) {
    final a = x.abs();
    final double r;
    if (a > 1e8) {
      // √(a²+1) = a to double precision; a² would overflow for large a.
      r = math.log(a) + math.ln2;
    } else {
      r = log1p(a + a * a / (1 + math.sqrt(a * a + 1)));
    }
    return x < 0 ? -r : r;
  }

  /// Inverse hyperbolic cosine of 1 + [t] (t ≥ 0), NaN for t < 0.
  ///
  /// Taking x − 1 instead of x keeps the result accurate just above 1,
  /// where the caller can compute the difference exactly.
  static double acosh1p(double t) {
    if (!(t >= 0)) return double.nan;
    if (t > 1e8) return math.log(t + 1) + math.ln2;
    return log1p(t + math.sqrt(2 * t + t * t));
  }

  /// Inverse hyperbolic cosine, NaN for x < 1.
  static double acosh(double x) => acosh1p(x - 1);

  /// Inverse hyperbolic tangent, NaN for |x| ≥ 1.
  static double atanh(double x) {
    final a = x.abs();
    if (!(a < 1)) return double.nan;
    final r = 0.5 * log1p(2 * a / (1 - a));
    return x < 0 ? -r : r;
  }
}
