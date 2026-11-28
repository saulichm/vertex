import 'dart:typed_data';

import '../eval/compiler.dart';

/// Adaptive sampling for function graphs (concept 10.8).
///
/// Samples [f] in the world range [`xMin`, `xMax`] and returns
/// polylines in screen coordinates (px, relative to the left viewport
/// edge). Each polyline is a `Float32List` with interleaved
/// `[x0, y0, x1, y1, …]`. Gaps in the domain (NaN, poles, jumps)
/// interrupt the polylines; vertical connecting lines never appear.
///
/// Refinement: an interval is split while a probe between its ends is
/// more than half a pixel off the chord, at most [maxDepth] times and
/// within a budget of [evaluationsPerStep] evaluations per base step
/// (unused budget carries over, so a pole or a steep flank gets more
/// than a smooth stretch). Locating the edge of a gap in the domain
/// draws on the same budget: a function with gaps everywhere
/// (`√sin(1000000x)`) costs no more than a smooth one that oscillates
/// as fast. The probe sits off the centre: a midpoint is
/// commensurate with the sample grid, so a fast oscillation would pass
/// every test and come out as a clean slow wave. Stretches that stay
/// above or below the view are not refined. [baseStepPx], [maxDepth]
/// and [evaluationsPerStep] together are the quality: lower values
/// during a gesture really reduce the work.
///
/// Interruptions: where refinement ends on a visible jump, the curve is
/// cut if the neighbours say it is a jump (flat on both sides, as for
/// `floor`) or a pole (both sides run away in opposite directions). A
/// steep or under-sampled continuous curve is not cut.
List<Float32List> sampleFunction(
  CompiledFn f, {
  required double xMin,
  required double xMax,
  required double unitsPerPxX,
  required double Function(double worldY) yToPx,
  required double viewHeightPx,
  double baseStepPx = 2.0,
  int maxDepth = 9,
  int evaluationsPerStep = 40,
}) {
  if (!(xMin < xMax) ||
      !(unitsPerPxX > 0) ||
      !(viewHeightPx > 0) ||
      !(baseStepPx > 0)) {
    return const [];
  }
  final sampler = _Sampler(
    f,
    xMin: xMin,
    xMax: xMax,
    unitsPerPxX: unitsPerPxX,
    yToPx: yToPx,
    viewHeightPx: viewHeightPx,
    baseStepPx: baseStepPx,
    maxDepth: maxDepth,
    evaluationsPerStep: evaluationsPerStep,
  );
  return sampler.run();
}

class _Sampler {
  _Sampler(
    this.f, {
    required this.xMin,
    required this.unitsPerPxX,
    required this.yToPx,
    required this.viewHeightPx,
    required double xMax,
    required double baseStepPx,
    required this.maxDepth,
    required this.evaluationsPerStep,
  }) : _lo = xMin - 2 * unitsPerPxX,
       _hi = xMax + 2 * unitsPerPxX,
       _stepX = baseStepPx * unitsPerPxX;

  final CompiledFn f;
  final double xMin;
  final double unitsPerPxX;
  final double Function(double worldY) yToPx;
  final double viewHeightPx;
  final int maxDepth;
  final int evaluationsPerStep;
  final double _lo;
  final double _hi;
  final double _stepX;

  final List<Float32List> out = [];
  List<double>? current;
  double _lastX = double.nan;

  /// Remaining evaluations for following curves into interruptions.
  int _breakBudget = 2000;

  /// Remaining evaluations for refinement and for locating domain edges
  /// (refilled per base step).
  int _budget = 0;

  /// [f] at [x], NaN where it is not finite. [f] is supplied by the
  /// caller and runs while painting: where it throws, the curve has a
  /// gap.
  double _eval(double x) {
    try {
      final v = f(x);
      return v.isFinite ? v : double.nan;
    } catch (_) {
      return double.nan;
    }
  }

  double _xPx(double worldX) => (worldX - xMin) / unitsPerPxX;

  double _clampY(double yPx) {
    if (yPx < -4 * viewHeightPx) return -4 * viewHeightPx;
    if (yPx > 5 * viewHeightPx) return 5 * viewHeightPx;
    return yPx;
  }

  void _emit(double wx, double wy) {
    current ??= <double>[];
    current!.add(_xPx(wx));
    current!.add(_clampY(yToPx(wy)));
    _lastX = wx;
  }

  void _break() {
    final c = current;
    if (c != null && c.length >= 4) {
      out.add(Float32List.fromList(c));
    }
    current = null;
    _lastX = double.nan;
  }

  /// Bisection of the domain boundary between the finite ([finiteX]) and
  /// the non-finite side. Returns the outermost point that is still
  /// finite, with its value.
  ///
  /// Goes on until the boundary is known to a quarter pixel and the
  /// curve has settled there (√x at 0) or left the screen (ln x at 0,
  /// 1/x next to a pole that hits a sample exactly). Stopping at the
  /// quarter pixel alone ends such a curve in mid-air, at a height that
  /// depends on where the samples happen to fall. Every evaluation
  /// counts against the refinement budget; the search ends where it is
  /// used up.
  (double, double) _bisectEdge(double finiteX, double finiteY, double nanX) {
    var lo = finiteX;
    var fLo = finiteY;
    var hi = nanX;
    final minWidth = 0.25 * unitsPerPxX;
    var yLo = yToPx(finiteY);
    for (var i = 0; i < 80 && _budget > 0; i++) {
      final m = (lo + hi) / 2;
      if (m == lo || m == hi) break;
      final fm = _eval(m);
      _budget--;
      if (fm.isFinite) {
        final yM = yToPx(fm);
        final settled = (yM - yLo).abs() < 0.25;
        lo = m;
        fLo = fm;
        yLo = yM;
        if ((hi - lo).abs() < minWidth && (settled || _offScreen(yM))) break;
      } else {
        hi = m;
        if ((hi - lo).abs() < minWidth && _offScreen(yLo)) break;
        if (i >= 12 && (hi - lo).abs() < minWidth * 1e-6) break;
      }
    }
    return (lo, fLo);
  }

  /// `true` if [yPx] is clearly outside the view (one height of margin).
  bool _offScreen(double yPx) =>
      !(yPx >= -viewHeightPx && yPx <= 2 * viewHeightPx);

  void _process(
    double a,
    double fa,
    double b,
    double fb,
    bool allowBreak,
    int depth,
  ) {
    final aNan = fa.isNaN;
    final bNan = fb.isNaN;
    if (aNan && bNan) {
      _break();
      return;
    }
    // Domain edge: the piece between the edge and the finite sample is
    // refined like any other (without break detection: a curve
    // that dives towards an asymptote is not a jump).
    if (!aNan && bNan) {
      final (t, ft) = _bisectEdge(a, fa, b);
      if (t == a) {
        _emitLeafPoint(a, fa);
      } else {
        _process(a, fa, t, ft, false, depth + 1);
      }
      _break();
      return;
    }
    if (aNan && !bNan) {
      _break();
      final (t, ft) = _bisectEdge(b, fb, a);
      if (t == b) {
        _emit(b, fb);
      } else {
        _process(t, ft, b, fb, false, depth + 1);
      }
      return;
    }
    if (depth > 40) {
      _break();
      return;
    }
    // Probe off the centre, alternating sides (see [sampleFunction]).
    final t = depth.isEven ? _probeLow : 1 - _probeLow;
    final m = a + (b - a) * t;
    if (m <= a || m >= b) {
      _emitLeafPoint(a, fa);
      _emitLeafPoint(b, fb);
      return;
    }
    final fm = _eval(m);
    _budget--;
    if (fm.isNaN) {
      if (_budget <= 0) {
        // No budget left to locate the two edges: a gap between a and b.
        _emitLeafPoint(a, fa);
        _break();
        _emit(b, fb);
        return;
      }
      _process(a, fa, m, double.nan, allowBreak, depth + 1);
      _process(m, double.nan, b, fb, allowBreak, depth + 1);
      return;
    }
    final ya = yToPx(fa);
    final yb = yToPx(fb);
    final ym = yToPx(fm);
    // All three above or all three below the view: nothing to see.
    if ((_above(ya) && _above(yb) && _above(ym)) ||
        (_below(ya) && _below(yb) && _below(ym))) {
      _emitLeafPoint(a, fa);
      _emitLeafPoint(b, fb);
      return;
    }
    final dev = (ym - (ya + (yb - ya) * t)).abs();
    final narrow = (b - a) <= 0.05 * unitsPerPxX;
    if (dev > 0.5 && depth < maxDepth && !narrow && _budget > 0) {
      _process(a, fa, m, fm, allowBreak, depth + 1);
      _process(m, fm, b, fb, allowBreak, depth + 1);
      return;
    }
    if (dev > 0.5) {
      if (allowBreak && (yb - ya).abs() > 1 && _isBreak(a, fa, b, fb)) {
        _emitBreak(a, fa, b, fb);
        return;
      }
      // The probe is a point of the curve: use it.
      _emitLeafPoint(a, fa);
      _emit(m, fm);
      _emitLeafPoint(b, fb);
      return;
    }
    _emitLeafPoint(a, fa);
    _emitLeafPoint(b, fb);
  }

  /// Position of the probe within an interval (the smaller of the two
  /// golden-section points; not a simple fraction of the sample step).
  static const double _probeLow = 0.4472135954999579;

  bool _above(double yPx) => yPx < -viewHeightPx;

  bool _below(double yPx) => yPx > 2 * viewHeightPx;

  /// `true` if the visible jump between the finite points [a] and [b]
  /// is an interruption rather than a steep piece of a continuous
  /// curve, judged by one neighbour on each side at the same distance.
  ///
  /// A jump: the curve hardly moves on both sides compared to the jump
  /// (`floor`). A pole: both sides run in the same direction and the
  /// jump goes back the other way (tan x from +∞ to −∞). A gap next to
  /// it is an interruption anyway.
  bool _isBreak(double a, double fa, double b, double fb) {
    final w = b - a;
    final fl = _eval(a - w);
    final fr = _eval(b + w);
    _budget -= 2;
    if (fl.isNaN || fr.isNaN) return true;
    final jump = fb - fa;
    final dl = fa - fl;
    final dr = fr - fb;
    if (jump.abs() > 4 * (dl.abs() + dr.abs())) return true;
    return dl * dr > 0 && jump * dl < 0 && jump.abs() > dl.abs() + dr.abs();
  }

  /// Interruption between the finite points [a] and [b].
  ///
  /// Follows the curve from both sides towards the place of the jump
  /// until it has settled (a step of `floor`) or left the screen (a
  /// pole, or a sample that sits right next to an asymptote), so the
  /// two ends do not stop short of it. The effort is bounded per curve
  /// ([_breakBudget]); beyond it the ends stay where they are.
  void _emitBreak(double a, double fa, double b, double fb) {
    var l = a;
    var yl = yToPx(fa);
    var r = b;
    var yr = yToPx(fb);
    // Points passed on the way (x, y interleaved).
    final left = <double>[];
    final right = <double>[];
    final narrow = 1e-3 * unitsPerPxX;
    for (var i = 0; i < 60 && _breakBudget > 0; i++) {
      if (_offScreen(yl) && _offScreen(yr)) break;
      final m = (l + r) / 2;
      if (m == l || m == r) break;
      final fm = _eval(m);
      _breakBudget--;
      if (fm.isNaN) break;
      final ym = yToPx(fm);
      // The jump lies in the half with the larger difference; the other
      // end moves up to the midpoint.
      final bool moved;
      if ((ym - yl).abs() >= (yr - ym).abs()) {
        moved = (ym - yr).abs() >= 0.25;
        if (moved) {
          right
            ..add(m)
            ..add(fm);
        }
        r = m;
        yr = ym;
      } else {
        moved = (ym - yl).abs() >= 0.25;
        if (moved) {
          left
            ..add(m)
            ..add(fm);
        }
        l = m;
        yl = ym;
      }
      // A step that no longer moves: the curve has settled at the jump.
      if (!moved && (r - l).abs() < narrow) break;
    }
    _emitLeafPoint(a, fa);
    for (var i = 0; i < left.length; i += 2) {
      _emit(left[i], left[i + 1]);
    }
    // The two ends met: it was a steep but continuous piece.
    if ((yl - yr).abs() >= 1) _break();
    for (var i = right.length - 2; i >= 0; i -= 2) {
      _emit(right[i], right[i + 1]);
    }
    _emit(b, fb);
  }

  /// Appends a leaf endpoint; chained to the previous leaf if `x`
  /// connects exactly (no duplicate after a gap).
  void _emitLeafPoint(double x, double y) {
    if (x != _lastX) _emit(x, y);
  }

  List<Float32List> run() {
    final n = ((_hi - _lo) / _stepX).ceil().clamp(1, 1 << 20);
    final xs = List<double>.generate(n + 1, (i) => _lo + i * _stepX);
    xs[n] = _hi;
    var fa = _eval(xs[0]);
    for (var i = 0; i < n; i++) {
      final fb = _eval(xs[i + 1]);
      // Unused budget carries over, up to twenty steps' worth.
      _budget += evaluationsPerStep;
      if (_budget > 20 * evaluationsPerStep) _budget = 20 * evaluationsPerStep;
      _process(xs[i], fa, xs[i + 1], fb, true, 0);
      fa = fb;
    }
    _break();
    return out;
  }
}
