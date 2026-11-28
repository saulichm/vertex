import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

import 'layout.dart';
import 'math_style.dart';

/// Paints [layout] onto [canvas] from the origin.
///
/// [cache] should be the same cache as for the layout (shared
/// painters). [freshSlot]/[freshScale] scale a freshly inserted
/// placeholder around its center (concept 9.9, editor only).
void paintLayout(
  Canvas canvas,
  RowLayout layout, {
  TextMeasureCache? cache,
  EditorPath? freshSlot,
  double freshScale = 1.0,
  EditorPath? markedStructure,
  Color? markColor,
}) {
  _paintBox(
    canvas,
    layout.box,
    Offset.zero,
    cache ?? TextMeasureCache(),
    freshSlot: freshSlot,
    freshScale: freshScale,
    mark: markColor == null ? null : _Mark.of(markedStructure, markColor),
  );
}

/// Marked structure (concept 7.5): node [index] of the row at [parent].
final class _Mark {
  const _Mark(this.parent, this.index, this.color);

  /// [structure] is the path of a slot of the marked node.
  static _Mark? of(EditorPath? structure, Color color) {
    if (structure == null || structure.isRoot) return null;
    final steps = structure.steps;
    return _Mark(
      EditorPath(steps.sublist(0, steps.length - 1)),
      steps.last.nodeIndex,
      color,
    );
  }

  final EditorPath parent;
  final int index;
  final Color color;
}

void _paintBox(
  Canvas canvas,
  LayoutBox box,
  Offset origin,
  TextMeasureCache cache, {
  required EditorPath? freshSlot,
  required double freshScale,
  _Mark? mark,
}) {
  switch (box) {
    case TextBox(
      :final text,
      :final fontSize,
      :final italic,
      :final tabular,
      :final color,
    ):
      cache
          .painter(
            text,
            fontSize: fontSize,
            italic: italic,
            tabular: tabular,
            color: color,
          )
          .paint(canvas, origin);
    case HRuleBox(:final width, :final thickness, :final color):
      canvas.drawRect(
        Rect.fromLTWH(origin.dx, origin.dy, width, thickness),
        Paint()..color = color,
      );
    case VRuleBox(:final height, :final thickness, :final color):
      canvas.drawRect(
        Rect.fromLTWH(origin.dx, origin.dy, thickness, height),
        Paint()..color = color,
      );
    case RootSignBox(
      :final width,
      :final height,
      :final thickness,
      :final hookWidth,
      :final color,
    ):
      canvas.drawPath(
        _rootPath(width, height, thickness, hookWidth).shift(origin),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    case StretchParenBox(
      :final left,
      :final width,
      :final height,
      :final thickness,
      :final color,
    ):
      canvas.drawPath(
        _parenPath(left, width, height, thickness).shift(origin),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness
          ..strokeCap = StrokeCap.round,
      );
    case PlaceholderBox(
      :final width,
      :final height,
      :final border,
      :final slot,
    ):
      var w = width;
      var h = height;
      var o = origin;
      if (freshSlot != null && freshSlot == slot && freshScale < 1) {
        w = width * freshScale;
        h = height * freshScale;
        o = origin + Offset((width - w) / 2, (height - h) / 2);
      }
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(MathMetrics.placeholderRadius),
      );
      canvas.drawPath(
        _dashed(Path()..addRRect(rrect)).shift(o),
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = MathMetrics.placeholderBorder,
      );
    case ChipBgBox(
      :final width,
      :final height,
      :final radius,
      :final background,
    ):
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(origin.dx, origin.dy, width, height),
          Radius.circular(radius),
        ),
        Paint()..color = background,
      );
    case RowBox(:final children, :final ascent, :final path):
      final marked = mark != null && mark.parent == path ? mark.index : -1;
      for (var i = 0; i < children.length; i++) {
        final child = children[i];
        final at = origin + Offset(child.dx, ascent - child.box.ascent);
        if (i == marked) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              (at & Size(child.box.width, child.box.height)).inflate(
                MathMetrics.markInflate,
              ),
              const Radius.circular(MathMetrics.placeholderRadius),
            ),
            Paint()..color = mark!.color,
          );
        }
        _paintBox(
          canvas,
          child.box,
          at,
          cache,
          freshSlot: freshSlot,
          freshScale: freshScale,
          mark: mark,
        );
      }
    case FreeBox(:final children):
      for (final child in children) {
        _paintBox(
          canvas,
          child.box,
          origin + Offset(child.dx, child.dy),
          cache,
          freshSlot: freshSlot,
          freshScale: freshScale,
          mark: mark,
        );
      }
  }
}

/// Root sign: short hook on the left, diagonal up, vinculum to the right.
Path _rootPath(double width, double height, double thickness, double hookW) {
  final tickTop = Offset(
    hookW * 0.25,
    math.max(thickness, height - thickness / 2 - hookW * 1.2),
  );
  final vertex = Offset(hookW * 0.6, height - thickness / 2);
  final joint = Offset(hookW - thickness * 0.25, thickness / 2);
  return Path()
    ..moveTo(tickTop.dx, tickTop.dy)
    ..lineTo(vertex.dx, vertex.dy)
    ..lineTo(joint.dx, joint.dy)
    ..lineTo(width, thickness / 2);
}

/// Scaling parenthesis as two arcs (left; mirrored for the right).
Path _parenPath(bool left, double width, double height, double thickness) {
  double mx(double x) => left ? x : width - x;
  final tipX = mx(width - thickness * 0.75);
  return Path()
    ..moveTo(tipX, thickness / 2)
    ..cubicTo(
      mx(width * 0.15),
      height * 0.06,
      mx(thickness / 2),
      height * 0.28,
      mx(thickness / 2),
      height * 0.5,
    )
    ..cubicTo(
      mx(thickness / 2),
      height * 0.72,
      mx(width * 0.15),
      height * 0.94,
      tipX,
      height - thickness / 2,
    );
}

/// Dashes [source] (dash/gap from [MathMetrics]).
Path _dashed(Path source) {
  final out = Path();
  for (final metric in source.computeMetrics()) {
    var d = 0.0;
    while (d < metric.length) {
      final end = math.min(d + MathMetrics.placeholderDash, metric.length);
      out.addPath(metric.extractPath(d, end), Offset.zero);
      d += MathMetrics.placeholderDash + MathMetrics.placeholderDashGap;
    }
  }
  return out;
}
