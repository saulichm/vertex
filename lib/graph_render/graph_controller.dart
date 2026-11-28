import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/colors.dart';
import '../design/tokens.dart';
import '../math_render/layout.dart';
import '../model/viewport.dart';
import '../state/graph.dart';

/// A curve ready to paint: path in screen coordinates plus style.
@immutable
final class CurvePaintData {
  const CurvePaintData({
    required this.name,
    required this.path,
    required this.color,
    required this.width,
    required this.opacity,
    this.preview = false,
  });

  /// Function name (hit test, selection; preview: empty).
  final String name;
  final Path path;
  final Color color;
  final double width;
  final double opacity;

  /// Preview curve (dashed, no hit test, concept 5.7/9.7).
  final bool preview;
}

/// Dashes [source] (dash [dash], gap [gap]).
Path dashPath(Path source, double dash, double gap) {
  final dashed = Path();
  for (final metric in source.computeMetrics()) {
    var start = 0.0;
    while (start < metric.length) {
      final end = (start + dash).clamp(0.0, metric.length);
      dashed.addPath(metric.extractPath(start, end), Offset.zero);
      start = end + gap;
    }
  }
  return dashed;
}

/// Sample cache, budget and live viewport of the canvas (concept 10.8).
///
/// The [viewport] is a `ValueNotifier` (no widget rebuild per frame);
/// every change re-samples synchronously (cache per function +
/// viewport). The controller itself is the repaint signal of the
/// painters (one signal for viewport and function changes).
class GraphCanvasController extends ChangeNotifier {
  GraphCanvasController({GraphViewport? initial})
    : viewport = ValueNotifier<GraphViewport>(
        initial ??
            const GraphViewport(
              centerX: 0,
              centerY: 0,
              unitsPerPxX: 0.05,
              unitsPerPxY: 0.05,
            ),
      ) {
    viewport.addListener(_onViewportChanged);
  }

  /// Live viewport (size-free; gestures write here).
  final ValueNotifier<GraphViewport> viewport;

  /// Measured axis labels (LRU, rule 8).
  final TextMeasureCache textCache = TextMeasureCache();

  /// Frame budget for sampling all curves (concept 10.8: 4 ms).
  /// Tests may lower it to check the degradation.
  Duration budget = const Duration(milliseconds: 4);

  /// Sampling quality at rest and while a gesture is over budget
  /// (see [sampleFunction]): the degraded mode halves the samples and
  /// cuts refinement depth and budget, so it really costs less.
  static const int fullDepth = 9;
  static const int fullEvaluationsPerStep = 40;
  static const int degradedDepth = 5;
  static const int degradedEvaluationsPerStep = 8;

  Size _size = Size.zero;
  GraphFunctions _functions = const GraphFunctions();
  GraphPreview? _preview;
  Map<String, FunctionDef> _definitions = const {};
  GraphEditState _edit = const GraphEditState();
  String? _selected;
  VxColors? _colors;
  bool _gestureActive = false;
  bool _degraded = false;
  Timer? _qualityTimer;
  final Map<String, _CachedCurve> _cache = {};

  /// Curves currently painted (fresh after [resample]).
  List<CurvePaintData> currentCurves = const [];

  /// Layout-bound viewport (`null` before the first layout).
  PlotViewport? get currentViewport =>
      _size.isEmpty ? null : PlotViewport.fromGraph(viewport.value, _size);

  /// `true` during degraded sampling (for tests only).
  bool get isDegraded => _degraded;

  /// Applies size, functions, preview, editing, selection and colors;
  /// re-samples (the cache makes unchanged cases cheap) and notifies the
  /// painters.
  void updateState({
    required Size size,
    required Map<String, FunctionDef> definitions,
    required GraphFunctions functions,
    required GraphEditState edit,
    required VxColors colors,
    String? selected,
    GraphPreview? preview,
  }) {
    _size = size;
    _definitions = definitions;
    _functions = functions;
    _preview = preview;
    _edit = edit;
    _colors = colors;
    _selected = selected;
    resample();
    notifyListeners();
  }

  /// Re-samples all visible functions (synchronously, with cache).
  /// Does not notify, see the class documentation.
  void resample() {
    final vp = currentViewport;
    final colors = _colors;
    if (vp == null || colors == null) {
      currentCurves = const [];
      return;
    }
    final stopwatch = Stopwatch()..start();
    final step = _degraded ? 4.0 : 2.0;
    final stale = !_edit.valid ? _edit.name : null;
    final curves = <CurvePaintData>[];
    for (final entry in _functions.compiled.entries) {
      final def = _definitions[entry.key];
      if (def == null || !def.visible) continue;
      final bodyHash = def.body.hashCode;
      final cached = _cache[entry.key];
      final Path path;
      final List<Float32List> polys;
      if (cached != null &&
          cached.bodyHash == bodyHash &&
          identical(cached.fn, entry.value) &&
          cached.viewport == vp &&
          cached.degraded == _degraded) {
        path = cached.path;
        polys = cached.polys;
      } else {
        polys = sampleFunction(
          entry.value,
          xMin: vp.xMin,
          xMax: vp.xMax,
          unitsPerPxX: vp.unitsPerPxX,
          yToPx: vp.yToPx,
          viewHeightPx: vp.sizePx.height,
          baseStepPx: step,
          maxDepth: _degraded ? degradedDepth : fullDepth,
          evaluationsPerStep: _degraded
              ? degradedEvaluationsPerStep
              : fullEvaluationsPerStep,
        );
        path = Path();
        for (final poly in polys) {
          path.moveTo(poly[0], poly[1]);
          for (var i = 2; i < poly.length; i += 2) {
            path.lineTo(poly[i], poly[i + 1]);
          }
        }
        _cache[entry.key] = _CachedCurve(
          bodyHash: bodyHash,
          fn: entry.value,
          viewport: vp,
          degraded: _degraded,
          path: path,
          polys: polys,
        );
      }
      curves.add(
        CurvePaintData(
          name: entry.key,
          path: path,
          color: colors.functionColor(def.colorIndex),
          width: entry.key == _selected
              ? VxTokens.curveWidthSelected
              : VxTokens.curveWidth,
          opacity: entry.key == stale ? 0.4 : 1,
        ),
      );
    }
    // Preview curve (expanded): dashed on top, no hit test.
    final preview = _preview;
    if (preview != null) {
      final cached = _cache[_previewKey];
      final Path path;
      if (cached != null &&
          cached.bodyHash == preview.bodyHash &&
          identical(cached.fn, preview.fn) &&
          cached.viewport == vp &&
          cached.degraded == _degraded) {
        path = cached.path;
      } else {
        final solid = Path();
        for (final poly in sampleFunction(
          preview.fn,
          xMin: vp.xMin,
          xMax: vp.xMax,
          unitsPerPxX: vp.unitsPerPxX,
          yToPx: vp.yToPx,
          viewHeightPx: vp.sizePx.height,
          baseStepPx: step,
          maxDepth: _degraded ? degradedDepth : fullDepth,
          evaluationsPerStep: _degraded
              ? degradedEvaluationsPerStep
              : fullEvaluationsPerStep,
        )) {
          solid.moveTo(poly[0], poly[1]);
          for (var i = 2; i < poly.length; i += 2) {
            solid.lineTo(poly[i], poly[i + 1]);
          }
        }
        path = dashPath(solid, VxTokens.previewDash, VxTokens.previewDashGap);
        _cache[_previewKey] = _CachedCurve(
          bodyHash: preview.bodyHash,
          fn: preview.fn,
          viewport: vp,
          degraded: _degraded,
          path: path,
          polys: const [],
        );
      }
      curves.add(
        CurvePaintData(
          name: '',
          path: path,
          color: colors.text2,
          width: VxTokens.previewCurveWidth,
          opacity: 1,
          preview: true,
        ),
      );
    } else {
      _cache.remove(_previewKey);
    }
    // Clear outdated entries (deleted/invisible functions).
    _cache.removeWhere(
      (name, _) =>
          name != _previewKey && !_functions.compiled.containsKey(name),
    );
    currentCurves = curves;
    stopwatch.stop();
    if (_gestureActive &&
        !_degraded &&
        curves.isNotEmpty &&
        stopwatch.elapsed > budget) {
      _degraded = true;
      resample();
    }
  }

  /// Name of the topmost curve within [tolerance] px around [px]
  /// (`null` if none hits; concept 8.2: 16 dp). The preview curve
  /// does not take part in the hit test.
  String? hitTest(Offset px, double tolerance) {
    final tol2 = tolerance * tolerance;
    for (var c = currentCurves.length - 1; c >= 0; c--) {
      if (currentCurves[c].preview) continue;
      final cached = _cache[currentCurves[c].name];
      if (cached == null) continue;
      for (final poly in cached.polys) {
        for (var i = 0; i + 3 < poly.length; i += 2) {
          if (_segDist2(
                px.dx,
                px.dy,
                poly[i],
                poly[i + 1],
                poly[i + 2],
                poly[i + 3],
              ) <=
              tol2) {
            return currentCurves[c].name;
          }
        }
      }
    }
    return null;
  }

  /// Squared distance point–segment (screen coordinates).
  static double _segDist2(
    double px,
    double py,
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    var t = len2 > 0 ? ((px - ax) * dx + (py - ay) * dy) / len2 : 0.0;
    t = t.clamp(0.0, 1.0);
    final cx = ax + t * dx - px;
    final cy = ay + t * dy - py;
    return cx * cx + cy * cy;
  }

  void _onViewportChanged() {
    resample();
    notifyListeners();
  }

  /// Start of a gesture (pan/pinch/animation): the budget is monitored.
  void beginGesture() {
    _gestureActive = true;
    _qualityTimer?.cancel();
    _qualityTimer = null;
  }

  /// End of a gesture: re-sample at full quality 150 ms later.
  void endGesture() {
    _gestureActive = false;
    if (!_degraded) return;
    _qualityTimer?.cancel();
    _qualityTimer = Timer(const Duration(milliseconds: 150), () {
      _qualityTimer = null;
      _degraded = false;
      resample();
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _qualityTimer?.cancel();
    viewport.removeListener(_onViewportChanged);
    viewport.dispose();
    super.dispose();
  }
}

/// Cache key of the preview curve (not a valid function name).
const String _previewKey = '';

final class _CachedCurve {
  const _CachedCurve({
    required this.bodyHash,
    required this.fn,
    required this.viewport,
    required this.degraded,
    required this.path,
    required this.polys,
  });

  final int bodyHash;

  /// Compiled function; variables, angle mode and `ans` live in the
  /// closure, so the body hash alone is not enough as a key.
  final CompiledFn fn;
  final PlotViewport viewport;
  final bool degraded;
  final Path path;

  /// Polylines in screen coordinates (hit test).
  final List<Float32List> polys;
}
