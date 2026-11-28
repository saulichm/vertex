import '../eval/compiler.dart';
import '../eval/environment.dart';
import '../workspace/definitions.dart';
import 'isolate_env.dart';
import 'poi.dart';
import 'request_json.dart';

/// Default search range of the POI expansion (concept 8.2: otherwise [−10, 10]).
const double autoFitDefaultSpan = 10;

/// Default search range for trigonometric functions in DEG mode:
/// [−360°, 360°] (two full periods instead of an almost straight piece
/// in [−10°, 10°]).
const double autoFitDegreeSpan = 360;

/// Default half span in x: [autoFitDegreeSpan] for DEG and a
/// trigonometric function ([usesAngles]), otherwise [autoFitDefaultSpan].
double defaultSpanFor({
  required AngleMode angleMode,
  required bool usesAngles,
}) => angleMode == AngleMode.deg && usesAngles
    ? autoFitDegreeSpan
    : autoFitDefaultSpan;

/// Expansion levels per function ([−10, 10] · 10ᵏ, k ≤ 2).
const int autoFitMaxExpansion = 2;

/// x margin around POIs (concept 8.2: 20 %).
const double autoFitMarginX = 0.2;

/// y margin around percentiles (concept 8.2: 15 %).
const double autoFitMarginY = 0.15;

/// Grid points of the y percentiles.
const int autoFitGridPoints = 800;

/// Auto-fit range for [fns] (concept 8.2).
///
/// x: all POIs found, with a 20 % margin (search in ±[span] with ×10
/// expansion per function, otherwise ±[span]). [span] is
/// [autoFitDefaultSpan] (10), for trigonometric functions in DEG mode
/// [autoFitDegreeSpan] (360, see [defaultSpanFor]). y: 5th to 95th
/// percentile of the samples in the x range plus a 15 % margin; for a
/// degenerate range (constant function) ±5 around the value.
/// [xOverride] fixes x (mini graph: ±[span]).
({double xMin, double xMax, double yMin, double yMax}) autoFitRanges({
  required Map<String, CompiledFn> fns,
  (double, double)? xOverride,
  double span = autoFitDefaultSpan,
}) {
  var (xMin, xMax) = xOverride ?? _fitX(fns, span);
  if (!xMin.isFinite || !xMax.isFinite || !(xMin < xMax)) {
    (xMin, xMax) = (-span, span);
  }
  var (yMin, yMax) = _fitY(fns, xMin, xMax);
  if (!yMin.isFinite || !yMax.isFinite || !(yMin < yMax)) {
    (yMin, yMax) = (-autoFitDefaultSpan, autoFitDefaultSpan);
  }
  return (xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax);
}

/// Fraction of the search range below which a POI cluster counts as a
/// single point (an extremum next to the intercept at 0 is found with
/// limited accuracy only).
const double _degenerateFraction = 1e-4;

(double, double) _fitX(Map<String, CompiledFn> fns, double baseSpan) {
  final xs = <double>[];
  for (final f in fns.values) {
    // Expand until non-degenerate POIs are found (a mere intercept at
    // 0 does not count, otherwise e.g. the minimum of (x−50)² would
    // never be seen). Without such a find, the first non-empty result
    // stays (a later, coarser level must not lose it).
    var best = const <double>[];
    var span = baseSpan;
    for (var k = 0; k <= autoFitMaxExpansion; k++, span *= 10) {
      final pois = findPois(
        f: f,
        xMin: -span,
        xMax: span,
        unitsPerPxX: 2 * span / autoFitGridPoints,
        centerX: 0,
      );
      final found = [for (final p in pois) p.x];
      if (found.isEmpty) continue;
      if (!_degenerate(found, 2 * span)) {
        best = found;
        break;
      }
      if (best.isEmpty) best = found;
    }
    xs.addAll(best);
  }
  if (xs.isEmpty) return (-baseSpan, baseSpan);
  var lo = xs.first;
  var hi = xs.first;
  for (final x in xs) {
    if (x < lo) lo = x;
    if (x > hi) hi = x;
  }
  final mid = (lo + hi) / 2;
  if (_degenerate([lo, hi], 2 * baseSpan)) {
    return (mid - 5, mid + 5);
  }
  final margin = (hi - lo) * autoFitMarginX;
  return (lo - margin, hi + margin);
}

/// `true` if the span of [xs] is degenerate (a point, not a range)
/// relative to the searched [range].
bool _degenerate(List<double> xs, double range) {
  var lo = xs.first;
  var hi = xs.first;
  for (final x in xs) {
    if (x < lo) lo = x;
    if (x > hi) hi = x;
  }
  final mid = (lo + hi) / 2;
  return (hi - lo) < 1e-9 * (mid.abs() > 1 ? mid.abs() : 1) ||
      (hi - lo) < _degenerateFraction * range;
}

(double, double) _fitY(Map<String, CompiledFn> fns, double xMin, double xMax) {
  final values = <double>[];
  final h = (xMax - xMin) / autoFitGridPoints;
  for (final f in fns.values) {
    for (var i = 0; i <= autoFitGridPoints; i++) {
      final v = f(xMin + h * i);
      if (v.isFinite) values.add(v);
    }
  }
  if (values.isEmpty) return (-autoFitDefaultSpan, autoFitDefaultSpan);
  values.sort();
  final lo = values[(0.05 * (values.length - 1)).round()];
  final hi = values[(0.95 * (values.length - 1)).round()];
  final mid = lo / 2 + hi / 2;
  final spread = hi - lo;
  if (!spread.isFinite) return (-autoFitDefaultSpan, autoFitDefaultSpan);
  if (spread < 1e-9 * (mid.abs() > 1 ? mid.abs() : 1)) {
    return (mid - 5, mid + 5);
  }
  final margin = spread * autoFitMarginY;
  return (lo - margin, hi + margin);
}

/// Serializable auto-fit request for `Isolate.run`.
class FitRequest {
  FitRequest({
    required this.bodies,
    required this.variables,
    required this.angleMode,
    this.ans,
    this.xMin,
    this.xMax,
    this.targets,
  });

  /// Bodies (MathRow JSON) of all functions, including ones only called.
  final Map<String, Map<String, Object?>> bodies;

  /// Functions to fit; `null` = all from [bodies].
  ///
  /// Separate from [bodies] so targets can call other user functions
  /// without those being fitted themselves.
  final Set<String>? targets;

  /// Variable values (Value JSON).
  final Map<String, Map<String, Object?>> variables;

  final AngleMode angleMode;

  /// `ans` value (Value JSON) or `null`.
  final Map<String, Object?>? ans;

  /// Fixed x (mini graph) or `null` (determine from POIs).
  final double? xMin;
  final double? xMax;

  Map<String, Object?> toJson() => {
    'bodies': bodies,
    'variables': variables,
    'angle': angleMode.name,
    if (ans != null) 'ans': ans,
    if (xMin != null) 'xMin': xMin,
    if (xMax != null) 'xMax': xMax,
    if (targets != null) 'targets': targets!.toList(),
  };

  /// Decodes a request (throws [FormatException] for a wrong shape).
  static FitRequest fromJson(Object? json) {
    final map = jsonObject(json, 'request');
    final ans = map['ans'];
    final xMin = map['xMin'];
    final xMax = map['xMax'];
    return FitRequest(
      bodies: jsonObjects(map['bodies'], 'bodies'),
      variables: jsonObjects(map['variables'], 'variables'),
      angleMode: jsonAngleMode(map['angle']),
      ans: ans == null ? null : jsonObject(ans, 'ans'),
      xMin: xMin == null ? null : jsonNumber(xMin, 'xMin'),
      xMax: xMax == null ? null : jsonNumber(xMax, 'xMax'),
      targets: jsonNames(map['targets'], 'targets'),
    );
  }
}

const _defaultRanges = (
  xMin: -autoFitDefaultSpan,
  xMax: autoFitDefaultSpan,
  yMin: -autoFitDefaultSpan,
  yMax: autoFitDefaultSpan,
);

/// Runs [request]: build the environment, compile, determine the range.
///
/// Broken entries are skipped; without a usable function [−10, 10]²
/// applies. Does not throw in release builds ([guardedAnalysis]).
({double xMin, double xMax, double yMin, double yMax}) runAutoFit(
  FitRequest request,
) => guardedAnalysis(_defaultRanges, () => _runAutoFit(request));

({double xMin, double xMax, double yMin, double yMax}) _runAutoFit(
  FitRequest request,
) {
  final code = IsolateCode.build(
    bodies: request.bodies,
    variables: request.variables,
    angleMode: request.angleMode,
    ans: request.ans,
  );
  final targets = request.targets;
  final fns = targets == null
      ? code.compiled
      : {
          for (final e in code.compiled.entries)
            if (targets.contains(e.key)) e.key: e.value,
        };
  if (fns.isEmpty) return _defaultRanges;
  final xMin = request.xMin;
  final xMax = request.xMax;
  // Trigonometric functions in DEG mode: search in degrees (concept 8.2).
  final usesAngles = fns.keys.any((name) {
    final row = code.rows[name];
    return row != null && usesAngleFunctions(row, functions: code.rows);
  });
  return autoFitRanges(
    fns: fns,
    xOverride: xMin != null && xMax != null ? (xMin, xMax) : null,
    span: defaultSpanFor(angleMode: request.angleMode, usesAngles: usesAngles),
  );
}

/// Entry point for `Isolate.run` (top-level function).
Map<String, double> autoFitEntry(Map<String, Object?> json) {
  final r = guardedAnalysis(
    _defaultRanges,
    () => _runAutoFit(FitRequest.fromJson(json)),
  );
  return {'xMin': r.xMin, 'xMax': r.xMax, 'yMin': r.yMin, 'yMax': r.yMax};
}
