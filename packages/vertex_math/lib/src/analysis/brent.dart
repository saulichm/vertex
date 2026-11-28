import '../eval/compiler.dart';

/// Zero of [f] in `[a, b]` using Brent's method.
///
/// Requires finite [f] at the boundaries with a sign change. [tol] is
/// the relative x tolerance (concept 10.8: 1e-14). Returns `double.nan`
/// if no zero can be bracketed (e.g. a gap in the interval).
double brentRoot(CompiledFn f, double a, double b, {double tol = 1e-14}) {
  final fa0 = f(a);
  final fb0 = f(b);
  if (!fa0.isFinite || !fb0.isFinite || fa0 * fb0 > 0) return double.nan;
  if (fa0 == 0) return a;
  if (fb0 == 0) return b;
  var fa = fa0;
  var fb = fb0;
  // Invariant: fa, fb finite with fa * fb < 0; |fb| <= |fa|;
  // a is the counterpoint, b the best estimate, c the previous one.
  if (fa.abs() < fb.abs()) {
    (a, b) = (b, a);
    (fa, fb) = (fb, fa);
  }
  var c = a;
  var fc = fa;
  var d = b - a;
  var e = d;
  for (var i = 0; i < 200; i++) {
    // Stop on the width of the bracket (not on |f|: a flat f such as
    // 1e-15·(x − 0.3) would otherwise stop immediately).
    if (fb == 0 || (a - b).abs() / 2 <= _xTol(a, b, tol)) return b;
    if (fa != fc && fb != fc) {
      // Inverse quadratic interpolation.
      final s =
          a * fb * fc / ((fa - fb) * (fa - fc)) +
          b * fa * fc / ((fb - fa) * (fb - fc)) +
          c * fa * fb / ((fc - fa) * (fc - fb));
      final cond1 = (s - (3 * a + b) / 4) * (s - b) >= 0;
      final cond2 = e.abs() < _xTol(a, b, tol) || (s - b).abs() >= e.abs() / 2;
      if (cond1 || cond2) {
        e = d = (a - b) / 2; // Bisection.
      } else {
        e = d;
        d = s - b;
      }
    } else {
      // Secant method.
      final s = b - fb * (b - a) / (fb - fa);
      final cond = (s - (3 * a + b) / 4) * (s - b) >= 0;
      if (cond) {
        e = d = (a - b) / 2; // Bisection.
      } else {
        e = d;
        d = s - b;
      }
    }
    double s = b + (d.abs() > _xTol(a, b, tol) ? d : _signedTol(a, b, tol));
    var fs = f(s);
    if (!fs.isFinite) {
      // Gap at the trial point: bisection midpoint, otherwise sampling.
      s = (a + b) / 2;
      fs = f(s);
      if (!fs.isFinite) {
        final rescue = _finiteSample(f, a, b);
        if (rescue == null) return double.nan;
        s = rescue.$1;
        fs = rescue.$2;
      }
    }
    c = b;
    fc = fb;
    if (fa * fs < 0) {
      b = s;
      fb = fs;
    } else {
      a = s;
      fa = fs;
    }
    if (fa.abs() < fb.abs()) {
      (a, b) = (b, a);
      (fa, fb) = (fb, fa);
    }
  }
  return b;
}

/// Minimum of [f] in `[a, b]` using Brent's method (parabolic
/// interpolation with golden section fallback).
///
/// Non-finite values count as +∞ (gaps repel).
/// For maxima, call `brentMinimum` on the negated [f].
double brentMinimum(CompiledFn f, double a, double b, {double tol = 1e-14}) {
  double g(double x) {
    final v = f(x);
    return v.isFinite ? v : double.infinity;
  }

  const gr = 0.3819660112501051; // 1 - 1/phi
  var x = a + gr * (b - a);
  var w = x;
  var v = x;
  var fx = g(x);
  var fw = fx;
  var fv = fx;
  var d = 0.0;
  var e = 0.0;
  for (var i = 0; i < 200; i++) {
    final m = (a + b) / 2;
    final t = tol * m.abs() + 1e-300;
    if ((x - m).abs() <= 2 * t - (b - a) / 2) return x;
    var u = x;
    var acceptParabola = e.abs() > t;
    if (acceptParabola) {
      // Try a parabola through (v, x, w).
      final r = (x - w) * (fx - fv);
      var q = (x - v) * (fx - fw);
      var p = (x - v) * q - (x - w) * r;
      q = 2 * (q - r);
      if (q > 0) {
        p = -p;
      } else {
        q = -q;
      }
      e = d;
      if (p.abs() < (q * e / 2).abs() && p > q * (a - x) && p < q * (b - x)) {
        d = p / q;
        u = x + d;
        if (u - a < 2 * t || b - u < 2 * t) {
          d = x < m ? t : -t;
          u = x + d;
        }
      } else {
        acceptParabola = false;
      }
    }
    if (!acceptParabola) {
      e = x < m ? b - x : a - x;
      d = gr * e;
      u = x + d;
    }
    final fu = g(u);
    if (fu <= fx) {
      if (u < x) {
        b = x;
      } else {
        a = x;
      }
      v = w;
      fv = fw;
      w = x;
      fw = fx;
      x = u;
      fx = fu;
    } else {
      if (u < x) {
        a = u;
      } else {
        b = u;
      }
      if (fu <= fw || w == x) {
        v = w;
        fv = fw;
        w = u;
        fw = fu;
      } else if (fu <= fv || v == x || v == w) {
        v = u;
        fv = fu;
      }
    }
  }
  return x;
}

/// Absolute x tolerance from the relative [tol].
double _xTol(double a, double b, double tol) =>
    tol * (a.abs() > b.abs() ? a.abs() : b.abs()) + 1e-300;

/// [tol] with the sign of the search direction (from b to the counterpoint a).
double _signedTol(double a, double b, double tol) {
  final t = _xTol(a, b, tol);
  return a >= b ? t : -t;
}

/// First finite sample in `(a, b)` (rescue for gaps).
(double, double)? _finiteSample(CompiledFn f, double a, double b) {
  for (var k = 1; k < 8; k++) {
    final x = a + (b - a) * k / 8;
    final v = f(x);
    if (v.isFinite) return (x, v);
  }
  return null;
}
