import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/colors.dart';
import '../design/motion.dart';
import 'graph_controller.dart';

/// Appearance scales of the POIs (concept 9.9): 0 → 1, staggered by
/// 20 ms per point, at most 200 ms in total.
///
/// [bornMs] are the appearance times in milliseconds (same clock as
/// [nowMs]), in the order of the POI list. A pure function for painters
/// and tests.
List<double> poiAppearScales({
  required List<double> bornMs,
  required double nowMs,
}) {
  final n = bornMs.length;
  if (n == 0) return const [];
  // Individual duration such that start offset + duration ≤ 200 ms.
  final dur = (200 - (n - 1) * 20).clamp(60.0, 140.0);
  return [
    for (var i = 0; i < n; i++)
      VxMotion.appear.transform(
        ((nowMs - bornMs[i] - i * 20) / dur).clamp(0.0, 1.0),
      ),
  ];
}

/// Carries the birth times in [born] over to [pois].
///
/// A POI that is already known keeps its time, a new one gets [nowMs],
/// and POIs that are gone are dropped. "Known" allows a small distance
/// ([toleranceX]/[toleranceY], half a pixel in the canvas): every
/// analysis runs on a new grid, so the same extremum comes back with x
/// differing in the last digits, and exact equality would replay the
/// appearance of all extrema after every pan. Returns `true` if a POI
/// is new.
bool reconcilePoiBorn(
  Map<Poi, double> born,
  List<Poi> pois, {
  required double nowMs,
  double toleranceX = 0,
  double toleranceY = 0,
}) {
  final previous = Map<Poi, double>.of(born);
  born.clear();
  var changed = false;
  for (final poi in pois) {
    var time = previous[poi];
    if (time == null) {
      for (final entry in previous.entries) {
        final old = entry.key;
        if (old.type == poi.type &&
            old.other == poi.other &&
            (old.x - poi.x).abs() <= toleranceX &&
            (old.y - poi.y).abs() <= toleranceY) {
          time = entry.value;
          break;
        }
      }
    }
    if (time == null) {
      time = nowMs;
      changed = true;
    }
    born[poi] = time;
  }
  return changed;
}

/// POIs, trace point and guide line (concept 8.3/8.4, layer 3).
///
/// Reads the live viewport from the [controller] (no sampling in
/// paint); notifies [repaint] on viewport and trace changes without
/// repainting the curve layer.
class OverlayPainter extends CustomPainter {
  OverlayPainter({
    required this.controller,
    required this.traceX,
    required this.pois,
    required this.poiScale,
    required this.traceFn,
    required this.traceColor,
    required this.colors,
    required super.repaint,
  });

  final GraphCanvasController controller;

  /// Effective trace x in world coordinates (`null` = no trace).
  final double? traceX;

  /// POIs of the selected function.
  final List<Poi> pois;

  /// Appearance scale per POI (parallel to [pois], 0…1, concept 9.9).
  final List<double> poiScale;

  /// Compiled selected function (`null` = no selection).
  final CompiledFn? traceFn;

  /// Color of the selected function.
  final Color? traceColor;

  final VxColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final view = controller.currentViewport;
    if (view == null) return;
    final bounds = Offset.zero & size;
    for (var i = 0; i < pois.length; i++) {
      final scale = i < poiScale.length ? poiScale[i] : 1.0;
      if (scale <= 0) continue;
      final p = view.toScreen(pois[i].x, pois[i].y);
      if (!bounds.inflate(8).contains(p)) continue;
      _paintPoi(canvas, p, pois[i], scale);
    }
    final fn = traceFn;
    final color = traceColor;
    final x = traceX;
    if (fn == null || color == null || x == null || !x.isFinite) return;
    final y = fn(x);
    if (!y.isFinite) return;
    final p = view.toScreen(x, y);
    // Thin vertical guide line to the x axis (tertiary color).
    final axisY = view.yToPx(0).clamp(0.0, size.height);
    canvas.drawLine(
      Offset(p.dx, p.dy),
      Offset(p.dx, axisY),
      Paint()
        ..color = colors.text3
        ..strokeWidth = 1,
    );
    // Crosshair point: 10 dp in the function color, 2 dp ring in the
    // background color.
    canvas.drawCircle(p, 7, Paint()..color = colors.bg);
    canvas.drawCircle(p, 5, Paint()..color = color);
  }

  void _paintPoi(Canvas canvas, Offset p, Poi poi, double scale) {
    final fnColor = traceColor;
    switch (poi.type) {
      case PoiType.zero:
        if (fnColor == null) return;
        canvas.drawCircle(p, 4 * scale, Paint()..color = fnColor);
      case PoiType.minimum || PoiType.maximum:
        if (fnColor == null) return;
        canvas.drawCircle(
          p,
          4 * scale,
          Paint()
            ..color = fnColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      case PoiType.intersection:
        canvas.drawCircle(p, 4 * scale, Paint()..color = colors.text1);
      case PoiType.yIntercept:
        canvas.drawCircle(
          p,
          4 * scale,
          Paint()
            ..color = colors.text1
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
    }
  }

  @override
  bool shouldRepaint(covariant OverlayPainter old) =>
      old.controller != controller ||
      old.traceX != traceX ||
      old.traceFn != traceFn ||
      old.traceColor != traceColor ||
      old.colors != colors ||
      !_doublesEqual(old.poiScale, poiScale) ||
      !_poisEqual(old.pois, pois);

  static bool _doublesEqual(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _poisEqual(List<Poi> a, List<Poi> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
