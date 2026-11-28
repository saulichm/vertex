import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Size-independent PlotViewport state: center and scale.
/// Persistable (concept 11.3: `graph.lastViewport`).
@immutable
final class GraphViewport {
  const GraphViewport({
    required this.centerX,
    required this.centerY,
    required this.unitsPerPxX,
    required this.unitsPerPxY,
  });

  /// Standard viewport: x ∈ [−10, 10] across the width, scale 1:1, origin
  /// centered (concept 8.2).
  ///
  /// [obscuredBottomPx]: height obscured at the bottom (function list
  /// sheet in portrait); the origin then lies in the middle of the
  /// visible range above it instead of behind the sheet. [xHalfSpan]:
  /// half x span (DEG + trigonometric function: 360); y keeps the scale
  /// of ±10.
  factory GraphViewport.standard(
    double widthPx, {
    double obscuredBottomPx = 0,
    double xHalfSpan = 10,
  }) {
    final units = widthPx > 0 ? 20 / widthPx : 0.05;
    final unitsX = widthPx > 0 ? 2 * xHalfSpan / widthPx : 0.05;
    final obscured = obscuredBottomPx > 0 ? obscuredBottomPx : 0.0;
    return GraphViewport(
      // The center of the canvas lies obscured/2 px below the origin.
      centerX: 0,
      centerY: obscured == 0 ? 0 : -obscured / 2 * units,
      unitsPerPxX: unitsX,
      unitsPerPxY: units,
    );
  }

  final double centerX;
  final double centerY;

  /// Units per pixel, per axis (axis lock while pinching).
  /// Valid range: 1e-12 to 1e12 (concept 8.2).
  final double unitsPerPxX;
  final double unitsPerPxY;

  /// Clamps the scale to [1e-12, 1e12]. Non-finite values (overflow in a
  /// fit, a broken gesture) fall back to the origin and the standard
  /// scale, so that NaN never reaches the canvas or the settings file.
  GraphViewport clamped() => GraphViewport(
    centerX: centerX.isFinite ? centerX : 0,
    centerY: centerY.isFinite ? centerY : 0,
    unitsPerPxX: _clampUnits(unitsPerPxX),
    unitsPerPxY: _clampUnits(unitsPerPxY),
  );

  static double _clampUnits(double units) {
    if (units.isNaN) return 0.05;
    return units.clamp(1e-12, 1e12);
  }

  GraphViewport copyWith({
    double? centerX,
    double? centerY,
    double? unitsPerPxX,
    double? unitsPerPxY,
  }) => GraphViewport(
    centerX: centerX ?? this.centerX,
    centerY: centerY ?? this.centerY,
    unitsPerPxX: unitsPerPxX ?? this.unitsPerPxX,
    unitsPerPxY: unitsPerPxY ?? this.unitsPerPxY,
  );

  @override
  bool operator ==(Object other) =>
      other is GraphViewport &&
      other.centerX == centerX &&
      other.centerY == centerY &&
      other.unitsPerPxX == unitsPerPxX &&
      other.unitsPerPxY == unitsPerPxY;

  @override
  int get hashCode => Object.hash(centerX, centerY, unitsPerPxX, unitsPerPxY);

  @override
  String toString() =>
      'GraphViewport(c=($centerX, $centerY), u=($unitsPerPxX, $unitsPerPxY))';
}

/// Layout-bound viewport with world↔screen mapping (concept 10.8).
@immutable
final class PlotViewport {
  const PlotViewport({
    required this.centerX,
    required this.centerY,
    required this.unitsPerPxX,
    required this.unitsPerPxY,
    required this.sizePx,
  });

  factory PlotViewport.fromGraph(GraphViewport g, Size size) => PlotViewport(
    centerX: g.centerX,
    centerY: g.centerY,
    unitsPerPxX: g.unitsPerPxX,
    unitsPerPxY: g.unitsPerPxY,
    sizePx: size,
  );

  final double centerX;
  final double centerY;
  final double unitsPerPxX;
  final double unitsPerPxY;
  final Size sizePx;

  double get xMin => centerX - unitsPerPxX * sizePx.width / 2;
  double get xMax => centerX + unitsPerPxX * sizePx.width / 2;
  double get yMin => centerY - unitsPerPxY * sizePx.height / 2;
  double get yMax => centerY + unitsPerPxY * sizePx.height / 2;

  /// World → screen (px, origin at the top left).
  Offset toScreen(double worldX, double worldY) =>
      Offset((worldX - xMin) / unitsPerPxX, (yMax - worldY) / unitsPerPxY);

  /// Screen (px) → world.
  (double, double) toWorld(Offset px) =>
      (xMin + px.dx * unitsPerPxX, yMax - px.dy * unitsPerPxY);

  /// y mapping as a closure for sampling.
  double yToPx(double worldY) => (yMax - worldY) / unitsPerPxY;

  @override
  bool operator ==(Object other) =>
      other is PlotViewport &&
      other.centerX == centerX &&
      other.centerY == centerY &&
      other.unitsPerPxX == unitsPerPxX &&
      other.unitsPerPxY == unitsPerPxY &&
      other.sizePx == sizePx;

  @override
  int get hashCode =>
      Object.hash(centerX, centerY, unitsPerPxX, unitsPerPxY, sizePx);
}

/// Range a viewport shows on a canvas.
typedef RangeBounds = ({double xMin, double xMax, double yMin, double yMax});

/// Range of [viewport] that is actually visible on a canvas of [size]:
/// the part above [obscuredBottom] px (function list sheet in portrait).
RangeBounds visibleRange(
  GraphViewport viewport,
  Size size, {
  double obscuredBottom = 0,
}) {
  final view = PlotViewport.fromGraph(viewport, size);
  final obscured = _obscured(size, obscuredBottom);
  return (
    xMin: view.xMin,
    xMax: view.xMax,
    yMin: view.yMin + obscured * view.unitsPerPxY,
    yMax: view.yMax,
  );
}

/// Viewport that shows [range] in the visible part of the canvas (see
/// [visibleRange]). `null` if the range cannot be shown: not finite,
/// empty, or beyond the zoom limits (it would be clamped silently).
GraphViewport? viewportForRange(
  RangeBounds range,
  Size size, {
  double obscuredBottom = 0,
}) {
  final values = [range.xMin, range.xMax, range.yMin, range.yMax];
  if (size.isEmpty || values.any((v) => !v.isFinite)) return null;
  if (!(range.xMin < range.xMax) || !(range.yMin < range.yMax)) return null;
  final obscured = _obscured(size, obscuredBottom);
  final unitsX = (range.xMax - range.xMin) / size.width;
  final unitsY = (range.yMax - range.yMin) / (size.height - obscured);
  bool inLimits(double u) => u >= 1e-12 && u <= 1e12;
  if (!inLimits(unitsX) || !inLimits(unitsY)) return null;
  return GraphViewport(
    centerX: range.xMin / 2 + range.xMax / 2,
    centerY: range.yMin / 2 + range.yMax / 2 - obscured / 2 * unitsY,
    unitsPerPxX: unitsX,
    unitsPerPxY: unitsY,
  );
}

/// At most half the height counts as obscured (as in the canvas).
double _obscured(Size size, double obscuredBottom) =>
    size.isEmpty ? 0 : obscuredBottom.clamp(0.0, size.height / 2).toDouble();
