import 'package:flutter/material.dart';

import 'graph_controller.dart';

/// Function curves (concept 8/9.7, layer 2).
///
/// Paints the precomputed paths from the [controller] (no sampling in
/// paint, no widget rebuild per frame).
class CurvesPainter extends CustomPainter {
  CurvesPainter({required this.controller, required super.repaint});

  final GraphCanvasController controller;

  @override
  void paint(Canvas canvas, Size size) {
    for (final curve in controller.currentCurves) {
      canvas.drawPath(
        curve.path,
        Paint()
          ..color = curve.color.withValues(alpha: curve.opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = curve.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CurvesPainter old) =>
      old.controller != controller;
}
