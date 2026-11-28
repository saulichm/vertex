import 'dart:math' as math;

import '../eval/compiler.dart';
import 'brent.dart';
import 'request_json.dart';

/// POI type (concept 8.1/8.4).
enum PoiType {
  /// Zero.
  zero,

  /// Local minimum.
  minimum,

  /// Local maximum.
  maximum,

  /// Intersection with another function ([Poi.other]).
  intersection,

  /// y-intercept.
  yIntercept,
}

/// Point of interest of a function (concept 10.8).
///
/// [x] and [y] are full `double` values; they are displayed with `≈`
/// and 6 significant digits.
class Poi {
  const Poi({required this.type, required this.x, required this.y, this.other});

  final PoiType type;
  final double x;
  final double y;

  /// Name of the other function for [PoiType.intersection].
  final String? other;

  Map<String, Object?> toJson() => {
    't': type.name,
    'x': x,
    'y': y,
    if (other != null) 'o': other,
  };

  /// Decodes a POI (throws [FormatException] for a wrong shape).
  static Poi fromJson(Object? json) {
    final map = jsonObject(json, 'poi');
    return Poi(
      type: PoiType.values.firstWhere(
        (type) => type.name == map['t'],
        orElse: () => throw FormatException('poi.t: unknown "${map['t']}"'),
      ),
      x: jsonNumber(map['x'], 'poi.x'),
      y: jsonNumber(map['y'], 'poi.y'),
      other: switch (map['o']) {
        null => null,
        final String name => name,
        _ => throw const FormatException('poi.o: not a string'),
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Poi &&
      other.type == type &&
      other.x == x &&
      other.y == y &&
      other.other == this.other;

  @override
  int get hashCode => Object.hash(type, x, y, other);

  @override
  String toString() =>
      'Poi($type, x=$x, y=$y${other == null ? '' : ', $other'})';
}

/// Finite value or `null` (gap).
double? _finite(double v) => v.isFinite ? v : null;

/// Number of grid intervals of the POI search (concept 10.8).
const int poiGridIntervals = 800;

/// Threshold for pole rejection: |f(x)| > 1e-9 · max(1, scale).
const double poiPoleReject = 1e-9;

/// Threshold for a double zero at an extremum: |f| < 1e-12.
const double poiDoubleZero = 1e-12;

/// The same relative to the movement of the curve around the extremum.
const double poiDoubleZeroRelative = 1e-8;

/// Value at a domain edge that counts as zero, relative to the value at
/// the neighbouring grid point (at least 1).
const double poiEdgeZero = 1e-6;

/// Relative x tolerance of the extremum search. Tighter is not
/// attainable for a minimum (about √ε) and only costs iterations.
const double poiExtremumTolerance = 1e-9;

/// Radius, as a fraction of the grid bracket, in which an extremum is
/// moved to a round x that is at least as good.
const double poiSnapFraction = 1e-3;

/// Distance of the continuity probes around an extremum candidate, as a
/// fraction of its grid bracket.
const double poiContinuityFraction = 1e-4;

/// Allowed change at the continuity probes, as a fraction of the
/// movement of the curve within the bracket.
const double poiContinuityTolerance = 1e-2;

/// Relative deduplication threshold (concept 10.8: 1e-9 relative).
const double poiDedupRelative = 1e-9;

/// Maximum POIs per function (concept 10.8: the 50 closest to the center).
const int poiMaxPerFunction = 50;

/// Searches POIs of [f] in `[xMin, xMax]` (concept 10.8).
///
/// [unitsPerPxX] is used for deduplication (< 0.5 px), [centerX] for
/// selecting the 50 closest POIs when the limit is exceeded. [others]
/// contains the compiled other visible functions (intersections).
List<Poi> findPois({
  required CompiledFn f,
  required double xMin,
  required double xMax,
  required double unitsPerPxX,
  required double centerX,
  Map<String, CompiledFn> others = const {},
}) {
  if (!xMin.isFinite || !xMax.isFinite || !(xMin < xMax)) {
    throw ArgumentError('Invalid range [$xMin, $xMax]');
  }
  final h = (xMax - xMin) / poiGridIntervals;
  final xs = List<double>.generate(poiGridIntervals + 1, (i) => xMin + h * i);
  final fs = [for (final x in xs) _finite(f(x))];

  final pois = <Poi>[];
  pois.addAll(_zeros(f, xs, fs, PoiType.zero, null));
  pois.addAll(_extrema(f, xs, fs));
  for (final entry in others.entries) {
    final g = entry.value;
    final hs = List<double?>.generate(xs.length, (i) {
      final a = fs[i];
      final b = _finite(g(xs[i]));
      if (a == null || b == null) return null;
      final d = a - b;
      return d.isFinite ? d : null;
    });
    double diff(double x) {
      final a = f(x);
      final b = g(x);
      if (!a.isFinite || !b.isFinite) return double.nan;
      final d = a - b;
      return d.isFinite ? d : double.nan;
    }

    // _zeros yields y = diff(x) ≈ 0; the intersection lies on f. Curves
    // that only touch (a tangent) do not change the sign of the
    // difference: they are the double zeros among its extrema.
    final cuts = [
      ..._zeros(diff, xs, hs, PoiType.intersection, entry.key),
      for (final poi in _extrema(diff, xs, hs))
        if (poi.type == PoiType.zero)
          Poi(type: PoiType.intersection, x: poi.x, y: 0, other: entry.key),
    ];
    for (final poi in cuts) {
      final y = f(poi.x);
      if (!y.isFinite) continue;
      pois.add(Poi(type: poi.type, x: poi.x, y: y, other: poi.other));
    }
  }
  if (xMin <= 0 && 0 <= xMax) {
    final v = f(0);
    if (v.isFinite) {
      pois.add(Poi(type: PoiType.yIntercept, x: 0, y: v));
    }
  }
  return _dedupAndCap(pois, unitsPerPxX: unitsPerPxX, centerX: centerX);
}

/// Zeros from the grid: sign change → Brent, exact grid zeros
/// directly; poles are discarded.
List<Poi> _zeros(
  CompiledFn f,
  List<double> xs,
  List<double?> fs,
  PoiType type,
  String? other,
) {
  var scale = 0.0;
  for (final v in fs) {
    if (v != null && v.abs() > scale) scale = v.abs();
  }
  scale = scale > 1 ? scale : 1;
  final result = <Poi>[];
  for (var i = 0; i < fs.length - 1; i++) {
    final a = xs[i];
    final b = xs[i + 1];
    final fa = fs[i];
    final fb = fs[i + 1];
    if (fa == null && fb == null) continue;
    if (fa == null || fb == null) {
      // Domain edge inside the interval (√(x−2) at 2, a semicircle at
      // ±2): the function may run into zero there.
      final edge = fa == null
          ? _edgeZero(f, b, fb!, a)
          : _edgeZero(f, a, fa, b);
      if (edge != null) {
        result.add(Poi(type: type, x: edge, y: 0, other: other));
      }
      continue;
    }
    if (fa == 0) {
      // A run of exact zeros is not a zero but a function that vanishes
      // on an interval (constant 0, underflow of e^x, identical
      // functions): no POI.
      // (A zero next to a gap is the edge case above.)
      final inRun = fb == 0 || (i > 0 && fs[i - 1] == 0);
      final atEdge = i > 0 && fs[i - 1] == null;
      if (!inRun && !atEdge) {
        result.add(Poi(type: type, x: a, y: 0, other: other));
      }
    } else if (fa * fb < 0) {
      final x = brentRoot(f, a, b);
      if (!x.isFinite) continue;
      final y = f(x);
      // Pole rejection (e.g. tan): not a real sign change through
      // zero but a jump through ±∞.
      if (!y.isFinite || y.abs() > poiPoleReject * scale) continue;
      result.add(Poi(type: type, x: x, y: y, other: other));
    }
    if (i == fs.length - 2 && fb == 0 && fa != 0) {
      result.add(Poi(type: type, x: b, y: 0, other: other));
    }
  }
  return result;
}

/// Zero at a domain edge between the finite grid point [finiteX] (value
/// [finiteY]) and the gap at [gapX], or `null`.
///
/// Bisects to the last finite x. It is a zero if the value there has
/// become negligible compared to the grid value (√ reaches about 1e-8
/// right next to its edge, never exactly 0, while ln x or 1/x grow). A
/// round x at which the function vanishes exactly is preferred.
double? _edgeZero(CompiledFn f, double finiteX, double finiteY, double gapX) {
  var lo = finiteX;
  var hi = gapX;
  for (var i = 0; i < 64; i++) {
    final m = (lo + hi) / 2;
    if (m == lo || m == hi) break;
    if (f(m).isFinite) {
      lo = m;
    } else {
      hi = m;
    }
  }
  final y = f(lo);
  if (!y.isFinite) return null;
  final reference = finiteY.abs() > 1 ? finiteY.abs() : 1;
  if (lo == finiteX ? y != 0 : y.abs() > poiEdgeZero * reference) return null;
  if (lo == finiteX) return lo;
  double g(double t) {
    final v = f(t);
    return v.isFinite ? v.abs() : double.infinity;
  }

  final a = finiteX < gapX ? finiteX : gapX;
  final b = finiteX < gapX ? gapX : finiteX;
  return _snapExtremum(g, lo, a, b);
}

/// Local extrema from the grid → Brent minimization.
/// An extremum with |f| < 1e-12 is also a (double) zero.
List<Poi> _extrema(CompiledFn f, List<double> xs, List<double?> fs) {
  final result = <Poi>[];
  for (var i = 1; i < fs.length - 1; i++) {
    final lo = fs[i - 1];
    final mi = fs[i];
    final hi = fs[i + 1];
    if (lo == null || mi == null || hi == null) continue;
    // ≥/≤ on the right: an extremum exactly between two grid points
    // gives two equal middle values; the next index does not fire
    // again because lo == mi holds there.
    final isMax = lo < mi && mi >= hi;
    final isMin = lo > mi && mi <= hi;
    if (!isMax && !isMin) continue;
    if (mi == hi) {
      // Two equal values: only an extremum if the curve turns back right
      // after them. Otherwise it is the start of a plateau (floor, min,
      // an exponential that underflows to 0).
      final next = i + 2 < fs.length ? fs[i + 2] : null;
      if (next == null || (isMax ? next >= mi : next <= mi)) continue;
    }
    double g(double t) => isMin ? f(t) : -f(t);
    final found = brentMinimum(
      g,
      xs[i - 1],
      xs[i + 1],
      tol: poiExtremumTolerance,
    );
    if (!found.isFinite) continue;
    final x = _snapExtremum(g, found, xs[i - 1], xs[i + 1]);
    final y = f(x);
    if (!y.isFinite) continue;
    // A pole or a jump is no extremum: next to a real one the curve is
    // continuous, so it barely moves compared to the grid differences
    // (quadratically for smooth curves, linearly for a kink like |x|).
    final delta = poiContinuityFraction * (xs[i + 1] - xs[i - 1]);
    final left = f(x - delta);
    final right = f(x + delta);
    // Scale: how far the curve moves within the bracket, including the
    // refined value (a sharp peak rises far above its grid values).
    var gridMove = (mi - lo).abs();
    for (final d in [(mi - hi).abs(), (y - lo).abs(), (y - hi).abs()]) {
      if (d > gridMove) gridMove = d;
    }
    final allowed = poiContinuityTolerance * gridMove;
    if (!left.isFinite ||
        !right.isFinite ||
        (left - y).abs() > allowed ||
        (right - y).abs() > allowed) {
      continue;
    }
    result.add(
      Poi(type: isMin ? PoiType.minimum : PoiType.maximum, x: x, y: y),
    );
    // Touching the axis: compared to how far the curve moves within
    // the bracket (an expanded (x−100)² only cancels to about 1e-12).
    final touch = poiDoubleZeroRelative * gridMove;
    if (y.abs() < (touch > poiDoubleZero ? touch : poiDoubleZero)) {
      result.add(Poi(type: PoiType.zero, x: x, y: y));
    }
  }
  return result;
}

/// Moves an extremum found at [x] in `[a, b]` to a nearby round number
/// if [g] (to be minimised) is at least as small there.
///
/// A minimiser cannot do better than about √ε in x (the function is
/// flat at the extremum, for x⁴ even far worse), so the minimum of
/// cos x − 1 comes out as −8.4·10⁻⁹ instead of 0. Candidates are
/// multiples of powers of ten, coarsest first, down to ten times the
/// search radius: an extremum at an arbitrary place (π/2) has no such
/// neighbour that is as good and stays untouched.
double _snapExtremum(CompiledFn g, double x, double a, double b) {
  final width = (b - a).abs();
  final radius = poiSnapFraction * width;
  if (!(radius > 0) || !radius.isFinite) return x;
  final gx = g(x);
  final lowest = (_log10(10 * radius)).ceil();
  final scale = x.abs() > width ? x.abs() : width;
  final highest = _log10(scale).floor() + 1;
  for (var k = highest; k >= lowest; k--) {
    final step = _pow10(k);
    final candidate = (x / step).roundToDouble() * step;
    if ((candidate - x).abs() > radius) continue;
    if (candidate <= a || candidate >= b) continue;
    final gc = g(candidate);
    if (gc.isFinite && gc <= gx) return candidate == 0 ? 0.0 : candidate;
  }
  return x;
}

double _log10(double v) => math.log(v) / math.ln10;

double _pow10(int k) => math.pow(10.0, k).toDouble();

/// Deduplicates (distance < 1e-9 relative or < 0.5 px) and caps at the
/// 50 POIs closest to the center (concept 10.8).
List<Poi> _dedupAndCap(
  List<Poi> pois, {
  required double unitsPerPxX,
  required double centerX,
}) {
  final byKey = <String, List<Poi>>{};
  for (final poi in pois) {
    final key = '${poi.type}:${poi.other ?? ''}';
    (byKey[key] ??= []).add(poi);
  }
  final deduped = <Poi>[];
  for (final group in byKey.values) {
    group.sort((a, b) => a.x.compareTo(b.x));
    var lastX = double.nan;
    for (final poi in group) {
      if (lastX.isNaN) {
        deduped.add(poi);
        lastX = poi.x;
        continue;
      }
      final dx = (poi.x - lastX).abs();
      final rel = poiDedupRelative * (poi.x.abs() > 1 ? poi.x.abs() : 1);
      final px = 0.5 * unitsPerPxX;
      if (dx >= rel && dx >= px) {
        deduped.add(poi);
        lastX = poi.x;
      }
    }
  }
  deduped.sort((a, b) => a.x.compareTo(b.x));
  if (deduped.length <= poiMaxPerFunction) return deduped;
  final byDistance = [...deduped]
    ..sort((a, b) => (a.x - centerX).abs().compareTo((b.x - centerX).abs()));
  final capped = byDistance.take(poiMaxPerFunction).toList()
    ..sort((a, b) => a.x.compareTo(b.x));
  return capped;
}
