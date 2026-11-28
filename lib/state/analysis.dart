import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../model/viewport.dart';
import 'failure_log.dart';
import 'graph.dart';
import 'history.dart';
import 'settings.dart';
import 'workspace.dart';

/// Runs [entry] with [payload] off the UI thread and returns its
/// result. [payload] and the result are plain JSON values (no closures).
typedef AnalysisRunner = Future<R> Function<R>(
  R Function(Map<String, Object?> payload) entry,
  Map<String, Object?> payload,
);

/// [AnalysisRunner] of the app: a short-lived isolate per analysis.
Future<R> runInIsolate<R>(
  R Function(Map<String, Object?> payload) entry,
  Map<String, Object?> payload,
) => Isolate.run(() => entry(payload));

/// How the graph analyses (POIs, auto-fit) leave the UI thread. Tests
/// replace it to run without an isolate or to make an analysis fail.
final analysisRunnerProvider = Provider<AnalysisRunner>((ref) => runInIsolate);

/// Debounce of the POI analysis (concept 10.8: 150 ms).
const Duration poiDebounce = Duration(milliseconds: 150);

/// POIs of the selected function (concept 10.8).
///
/// Trigger: selection, or a viewport change while a selection is
/// active, debounced by 150 ms. The analysis runs through
/// [analysisRunnerProvider]; only [PoiRequest] JSON is passed (no
/// closures). Without a valid selection the result is empty.
///
/// POIs are an aid on top of the curve: if the analysis fails, the
/// result is empty as well (the curve still shows and traces) and the
/// failure is logged ([logFailure]).
final poiProvider = FutureProvider<List<Poi>>((ref) async {
  final run = ref.watch(analysisRunnerProvider);
  // Only the name: the trace position changes with every drag and POI
  // tap and must not restart the analysis.
  final name = ref.watch(graphSelectionProvider.select((s) => s.name));
  final workspace = ref.watch(workspaceProvider);
  final def = name == null ? null : workspace.functions[name];
  final viewport = ref.watch(graphViewportProvider);
  final size = ref.watch(graphCanvasSizeProvider);
  final standard = ref.watch(graphStandardViewportProvider);
  final angleMode = ref.watch(settingsProvider.select((s) => s.angleMode));
  final ans = ref.watch(historyProvider.select((h) => h.ans));
  if (def == null || !def.visible || size.isEmpty) return const [];
  // Debounce (trailing edge): every change restarts the timer; the
  // provider discards outdated futures.
  // A timer that dies with this run of the provider: a superseded or
  // disposed run must not leave a pending timer behind.
  final debounce = Completer<void>();
  final timer = Timer(poiDebounce, debounce.complete);
  ref.onDispose(timer.cancel);
  await debounce.future;
  if (ref.mounted) {
    // Range: visible x range ± 25 % (concept 10.8).
    final vp = PlotViewport.fromGraph(viewport ?? standard, size);
    final span = vp.xMax - vp.xMin;
    final request = PoiRequest(
      target: name!,
      bodies: {
        for (final entry in workspace.functions.entries)
          entry.key: EditorJson.rowToJson(entry.value.body),
      },
      others: {
        for (final entry in workspace.functions.entries)
          if (entry.value.visible && entry.key != name) entry.key,
      },
      variables: {
        for (final entry in workspace.variables.entries)
          entry.key: EditorJson.valueToJson(entry.value.value),
      },
      angleMode: angleMode,
      ans: EditorJson.valueToJson(ans),
      xMin: vp.xMin - span * 0.25,
      xMax: vp.xMax + span * 0.25,
      unitsPerPxX: vp.unitsPerPxX,
      centerX: vp.centerX,
    );
    // Sendable data only (no PoiRequest object).
    final payload = request.toJson();
    try {
      final json = await run(poiAnalysisEntry, payload);
      return [for (final e in json) Poi.fromJson(e)];
    } on Object catch (error, stack) {
      logFailure('POI analysis', error, stack);
      return const [];
    }
  }
  return const [];
});

/// Computes the auto-fit viewport off the UI thread with [run]
/// (concept 8.2).
///
/// [bodies] contains all bodies (including called helper functions);
/// [names] restricts the ones to fit to a subset. `null` without a
/// canvas size, without a usable range, and if the analysis fails (the
/// failure is logged, [logFailure]): the fit is a convenience, the
/// caller then leaves the viewport as it is. The caller commits the
/// result (the canvas animates, concept 9.9).
///
/// [obscuredBottom] returns, after the analysis, the height obscured at
/// the bottom (sheet, [graphObscuredBottomProvider]); the range is then
/// fitted into the visible part above it.
Future<GraphViewport?> autoFitViewport({
  required Map<String, MathRow> bodies,
  required Map<String, Value> variables,
  required AngleMode angleMode,
  required Value ans,
  required Size size,
  Set<String>? names,
  double Function()? obscuredBottom,
  AnalysisRunner run = runInIsolate,
}) async {
  if (size.isEmpty) return null;
  final request = FitRequest(
    bodies: {
      for (final entry in bodies.entries)
        entry.key: EditorJson.rowToJson(entry.value),
    },
    targets: names,
    variables: {
      for (final entry in variables.entries)
        entry.key: EditorJson.valueToJson(entry.value),
    },
    angleMode: angleMode,
    ans: EditorJson.valueToJson(ans),
  );
  final payload = request.toJson();
  final double xMin, xMax, yMin, yMax;
  try {
    final json = await run(autoFitEntry, payload);
    xMin = json['xMin']!;
    xMax = json['xMax']!;
    yMin = json['yMin']!;
    yMax = json['yMax']!;
  } on Object catch (error, stack) {
    logFailure('Auto-fit', error, stack);
    return null;
  }
  // Read only after the analysis: the sheet may have grown in the
  // meantime (first function). At most half the height counts as
  // obscured.
  final obscured = (obscuredBottom?.call() ?? 0)
      .clamp(0.0, size.height / 2)
      .toDouble();
  final ranges = [xMin, xMax, yMin, yMax];
  if (ranges.any((v) => !v.isFinite) || !(xMin < xMax) || !(yMin < yMax)) {
    return null;
  }
  final visibleH = size.height - obscured;
  var unitsPerPxX = (xMax - xMin) / size.width;
  var unitsPerPxY = (yMax - yMin) / visibleH;
  var centerX = (xMin + xMax) / 2;
  var midY = (yMin + yMax) / 2;
  // A range beyond the zoom limits cannot be shown as a whole: clamp the
  // scale and move the center to a part that exists (the axis if it is
  // inside the range, otherwise the nearer bound). Keeping the middle
  // of the unclamped range would show nothing.
  if (unitsPerPxX > 1e12) {
    unitsPerPxX = 1e12;
    centerX = xMin <= 0 && 0 <= xMax ? 0 : (xMin > 0 ? xMin : xMax);
  }
  if (unitsPerPxY > 1e12) {
    unitsPerPxY = 1e12;
    midY = yMin <= 0 && 0 <= yMax ? 0 : (yMin > 0 ? yMin : yMax);
  }
  return GraphViewport(
    centerX: centerX,
    centerY: midY - obscured / 2 * unitsPerPxY,
    unitsPerPxX: unitsPerPxX,
    unitsPerPxY: unitsPerPxY,
  ).clamped();
}
