import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../design/colors.dart';
import '../model/viewport.dart';
import 'graph_controller.dart';
import 'grid.dart';

/// Grid, axes and labels (concept 8.5, layer 1).
///
/// Reads the PlotViewport live from the [controller] (no widget rebuild
/// per frame); [gridFade] fades in new grid steps over 120 ms.
class GridPainter extends CustomPainter {
  GridPainter({
    required this.controller,
    required this.gridFade,
    required this.showGrid,
    required this.showLabels,
    required this.colors,
    required this.separator,
    this.degreesX = false,
    required super.repaint,
  });

  final GraphCanvasController controller;
  final ValueListenable<double> gridFade;
  final bool showGrid;
  final bool showLabels;
  final VxColors colors;
  final String separator;

  /// x axis in degrees (DEG + trigonometric function): steps from
  /// [GridMath.degreeSteps], labels with "°".
  final bool degreesX;

  double _majorX(double unitsPerPx) => degreesX
      ? GridMath.majorStepDegrees(unitsPerPx)
      : GridMath.majorStep(unitsPerPx);

  @override
  void paint(Canvas canvas, Size size) {
    final viewport = controller.currentViewport;
    if (viewport == null) return;
    if (showGrid) _paintGrid(canvas, viewport);
    _paintAxes(canvas, viewport);
    if (showLabels) _paintLabels(canvas, viewport);
  }

  void _paintGrid(Canvas canvas, PlotViewport viewport) {
    final fade = gridFade.value.clamp(0.0, 1.0);
    final stepX = _majorX(viewport.unitsPerPxX);
    final stepY = GridMath.majorStep(viewport.unitsPerPxY);
    final minor = Paint()
      ..color = colors.gridMinor.withValues(alpha: fade)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = colors.gridMajor.withValues(alpha: fade)
      ..strokeWidth = 1;
    _lines(
      canvas,
      viewport,
      degreesX ? GridMath.minorStepDegrees(stepX) : GridMath.minorStep(stepX),
      viewport.unitsPerPxX,
      true,
      minor,
      isMinor: true,
    );
    _lines(
      canvas,
      viewport,
      GridMath.minorStep(stepY),
      viewport.unitsPerPxY,
      false,
      minor,
      isMinor: true,
    );
    _lines(canvas, viewport, stepX, viewport.unitsPerPxX, true, major);
    _lines(canvas, viewport, stepY, viewport.unitsPerPxY, false, major);
  }

  void _lines(
    Canvas canvas,
    PlotViewport viewport,
    double step,
    double unitsPerPx,
    bool vertical,
    Paint paint, {
    bool isMinor = false,
  }) {
    // Hide the fine grid below 14 dp spacing.
    if (isMinor && step / unitsPerPx < 14) return;
    final w = viewport.sizePx.width;
    final h = viewport.sizePx.height;
    if (vertical) {
      for (final v in GridMath.lines(viewport.xMin, viewport.xMax, step)) {
        final x = viewport.toScreen(v, 0).dx;
        canvas.drawLine(Offset(x, 0), Offset(x, h), paint);
      }
    } else {
      for (final v in GridMath.lines(viewport.yMin, viewport.yMax, step)) {
        final y = viewport.toScreen(0, v).dy;
        canvas.drawLine(Offset(0, y), Offset(w, y), paint);
      }
    }
  }

  void _paintAxes(Canvas canvas, PlotViewport viewport) {
    final paint = Paint()
      ..color = colors.text1.withValues(alpha: 0.7)
      ..strokeWidth = 1.25;
    final w = viewport.sizePx.width;
    final h = viewport.sizePx.height;
    if (viewport.yMin <= 0 && 0 <= viewport.yMax) {
      final y = viewport.toScreen(0, 0).dy;
      canvas.drawLine(Offset(0, y), Offset(w, y), paint);
    }
    if (viewport.xMin <= 0 && 0 <= viewport.xMax) {
      final x = viewport.toScreen(0, 0).dx;
      canvas.drawLine(Offset(x, 0), Offset(x, h), paint);
    }
  }

  void _paintLabels(Canvas canvas, PlotViewport viewport) {
    final stepX = _majorX(viewport.unitsPerPxX);
    final degreeLabels = degreesX && GridMath.degreeSteps.contains(stepX);
    final stepY = GridMath.majorStep(viewport.unitsPerPxY);
    final xAxisVisible = viewport.yMin <= 0 && 0 <= viewport.yMax;
    final yAxisVisible = viewport.xMin <= 0 && 0 <= viewport.xMax;
    final axisX = viewport.toScreen(0, 0).dx;
    final axisY = viewport.toScreen(0, 0).dy;
    for (final v in GridMath.lines(viewport.xMin, viewport.xMax, stepX)) {
      if (v == 0) continue; // 0 only once, at the origin
      final label = GridMath.label(v, stepX, separator);
      final text = degreeLabels ? '$label°' : label;
      final tp = controller.textCache.painter(
        text,
        fontSize: 12,
        italic: false,
        tabular: true,
        color: colors.text2,
      );
      var cx = viewport.toScreen(v, 0).dx;
      if (yAxisVisible && (cx - axisX).abs() < tp.width / 2 + 8) continue;
      // A canvas narrower than the label has no room for it (and clamp
      // would throw for lower > upper).
      final minX = tp.width / 2 + 2;
      final maxX = viewport.sizePx.width - tp.width / 2 - 2;
      if (cx.isNaN || maxX < minX) continue;
      cx = cx.clamp(minX, maxX);
      if (xAxisVisible) {
        var top = axisY + 5;
        if (top + tp.height > viewport.sizePx.height) {
          top = axisY - 5 - tp.height;
        }
        tp.paint(canvas, Offset(cx - tp.width / 2, top));
      } else {
        _plaqueLabel(
          canvas,
          tp,
          cx - tp.width / 2,
          viewport.sizePx.height - 4 - tp.height,
        );
      }
    }
    for (final v in GridMath.lines(viewport.yMin, viewport.yMax, stepY)) {
      if (v == 0) continue;
      final text = GridMath.label(v, stepY, separator);
      final tp = controller.textCache.painter(
        text,
        fontSize: 12,
        italic: false,
        tabular: true,
        color: colors.text2,
      );
      var cy = viewport.toScreen(0, v).dy;
      if (xAxisVisible && (cy - axisY).abs() < tp.height / 2 + 8) continue;
      final minY = tp.height / 2 + 2;
      final maxY = viewport.sizePx.height - tp.height / 2 - 2;
      if (cy.isNaN || maxY < minY) continue;
      cy = cy.clamp(minY, maxY);
      if (yAxisVisible) {
        var left = axisX - 5 - tp.width;
        if (left < 0) left = axisX + 5;
        tp.paint(canvas, Offset(left, cy - tp.height / 2));
      } else {
        _plaqueLabel(canvas, tp, 4, cy - tp.height / 2);
      }
    }
    if (xAxisVisible && yAxisVisible) {
      final tp = controller.textCache.painter(
        '0',
        fontSize: 12,
        italic: false,
        tabular: true,
        color: colors.text2,
      );
      tp.paint(canvas, Offset(axisX - 5 - tp.width, axisY + 5));
    }
  }

  void _plaqueLabel(Canvas canvas, TextPainter tp, double left, double top) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left - 4, top - 2, tp.width + 8, tp.height + 4),
        const Radius.circular(4),
      ),
      Paint()..color = colors.bg,
    );
    tp.paint(canvas, Offset(left, top));
  }

  @override
  bool shouldRepaint(covariant GridPainter old) =>
      old.controller != controller ||
      old.showGrid != showGrid ||
      old.showLabels != showLabels ||
      old.colors != colors ||
      old.separator != separator ||
      old.degreesX != degreesX;
}
