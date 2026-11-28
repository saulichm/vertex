import '../eval/environment.dart';
import 'isolate_env.dart';
import 'poi.dart';
import 'request_json.dart';

/// Serializable POI analysis request for `Isolate.run` (concept 10.8).
///
/// Contains JSON data only (no closures); compiling happens in the
/// isolate.
class PoiRequest {
  PoiRequest({
    required this.target,
    required this.bodies,
    required this.variables,
    required this.angleMode,
    this.ans,
    required this.xMin,
    required this.xMax,
    required this.unitsPerPxX,
    required this.centerX,
    this.others,
  });

  /// Name of the analyzed function.
  final String target;

  /// Bodies (MathRow JSON) of all functions, including hidden ones, so
  /// calls between user functions can be resolved.
  final Map<String, Map<String, Object?>> bodies;

  /// Functions for intersections; `null` = all except [target].
  final Set<String>? others;

  /// Variable values (Value JSON).
  final Map<String, Map<String, Object?>> variables;

  final AngleMode angleMode;

  /// `ans` value (Value JSON) or `null`.
  final Map<String, Object?>? ans;

  final double xMin;
  final double xMax;
  final double unitsPerPxX;
  final double centerX;

  Map<String, Object?> toJson() => {
    'target': target,
    'bodies': bodies,
    'variables': variables,
    'angle': angleMode.name,
    if (ans != null) 'ans': ans,
    'xMin': xMin,
    'xMax': xMax,
    'unitsPerPxX': unitsPerPxX,
    'centerX': centerX,
    if (others != null) 'others': others!.toList(),
  };

  /// Decodes a request (throws [FormatException] for a wrong shape).
  static PoiRequest fromJson(Object? json) {
    final map = jsonObject(json, 'request');
    final ans = map['ans'];
    return PoiRequest(
      target: switch (map['target']) {
        final String name => name,
        _ => throw const FormatException('target: not a string'),
      },
      bodies: jsonObjects(map['bodies'], 'bodies'),
      variables: jsonObjects(map['variables'], 'variables'),
      angleMode: jsonAngleMode(map['angle']),
      ans: ans == null ? null : jsonObject(ans, 'ans'),
      xMin: jsonNumber(map['xMin'], 'xMin'),
      xMax: jsonNumber(map['xMax'], 'xMax'),
      unitsPerPxX: jsonNumber(map['unitsPerPxX'], 'unitsPerPxX'),
      centerX: jsonNumber(map['centerX'], 'centerX'),
      others: jsonNames(map['others'], 'others'),
    );
  }
}

/// Runs [request]: build the environment, compile, search POIs.
///
/// Broken entries are skipped; if the target is unusable or the range
/// is empty, the result is empty. Does not throw in release builds
/// ([guardedAnalysis]).
List<Poi> runPoiAnalysis(PoiRequest request) =>
    guardedAnalysis(const [], () => _runPoiAnalysis(request));

/// Entry point for `Isolate.run` (top-level function).
List<Map<String, Object?>> poiAnalysisEntry(Map<String, Object?> json) =>
    guardedAnalysis(const [], () {
      final request = PoiRequest.fromJson(json);
      return [for (final poi in _runPoiAnalysis(request)) poi.toJson()];
    });

List<Poi> _runPoiAnalysis(PoiRequest request) {
  if (!request.xMin.isFinite ||
      !request.xMax.isFinite ||
      !(request.xMin < request.xMax)) {
    return const [];
  }
  final code = IsolateCode.build(
    bodies: request.bodies,
    variables: request.variables,
    angleMode: request.angleMode,
    ans: request.ans,
  );
  final target = code.compiled[request.target];
  if (target == null) return const [];
  final names = request.others;
  final others = {
    for (final e in code.compiled.entries)
      if (e.key != request.target && (names == null || names.contains(e.key)))
        e.key: e.value,
  };
  return findPois(
    f: target,
    xMin: request.xMin,
    xMax: request.xMax,
    unitsPerPxX: request.unitsPerPxX,
    centerX: request.centerX,
    others: others,
  );
}
