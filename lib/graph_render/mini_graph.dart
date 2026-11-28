import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/colors.dart';
import '../state/graph.dart';
import '../state/history.dart';
import '../state/settings.dart';
import '../state/workspace.dart';

/// Half x span of the mini graph for [body] (concept 8.2): ±360 for DEG
/// and a trigonometric function (also through called [functions]),
/// otherwise ±10. Otherwise sin(x) over ±10° would be almost a line.
double miniGraphHalfSpan({
  required MathRow body,
  required Map<String, FunctionDef> functions,
  required AngleMode angleMode,
}) => defaultSpanFor(
  angleMode: angleMode,
  usesAngles:
      angleMode == AngleMode.deg &&
      usesAngleFunctions(
        body,
        functions: {
          for (final entry in functions.entries) entry.key: entry.value.body,
        },
      ),
);

/// Mini graph 64 × 32 dp for function cards (concept 10.8).
///
/// Samples once ([autoFitRanges] with fixed x ∈ [−10, 10], for DEG and
/// a trigonometric function x ∈ [−360, 360], concept 8.2) and caches
/// the result as a [ui.Picture] (key: body, color, theme, angle mode,
/// span, environment and, if used, `ans`).
class MiniGraph extends ConsumerStatefulWidget {
  const MiniGraph({
    super.key,
    required this.body,
    required this.color,
    this.size = const Size(64, 32),
  });

  /// Function body.
  final MathRow body;

  /// Curve color.
  final Color color;

  /// Canvas; large previews are sampled directly at this size.
  final Size size;

  @override
  ConsumerState<MiniGraph> createState() => _MiniGraphState();
}

class _MiniGraphState extends ConsumerState<MiniGraph> {
  ui.Picture? _picture;
  _MiniKey? _key;

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  /// Compiles and paints only when an input changed ([_MiniKey] holds
  /// all of them: besides the body also the environment and `ans`, so a
  /// changed variable or called function repaints the thumbnail).
  void _ensurePicture(_MiniKey key, VxColors colors) {
    if (_key == key) return;
    _key = key;
    _picture?.dispose();
    _picture = null;
    final fn = compileExpression(
      body: key.body,
      env: key.env,
      angleMode: key.angleMode,
      ans: key.ans,
    );
    if (fn == null) return;
    final w = widget.size.width;
    final h = widget.size.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _paintInto(canvas, fn, colors, w, h, key.span);
    _picture = recorder.endRecording();
  }

  void _paintInto(
    Canvas canvas,
    CompiledFn fn,
    VxColors colors,
    double w,
    double h,
    double span,
  ) {
    final fit = autoFitRanges(fns: {'m': fn}, xOverride: (-span, span));
    double yToPx(double y) => h - (y - fit.yMin) / (fit.yMax - fit.yMin) * h;
    final axis = Paint()
      ..color = colors.text3
      ..strokeWidth = 1;
    if (fit.yMin <= 0 && 0 <= fit.yMax) {
      final y = yToPx(0);
      canvas.drawLine(Offset(0, y), Offset(w, y), axis);
    }
    canvas.drawLine(Offset(w / 2, 0), Offset(w / 2, h), axis);
    final polys = sampleFunction(
      fn,
      xMin: -span,
      xMax: span,
      unitsPerPxX: 2 * span / w,
      yToPx: yToPx,
      viewHeightPx: h,
    );
    final paint = Paint()
      ..color = widget.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final poly in polys) {
      final path = Path()..moveTo(poly[0], poly[1]);
      for (var i = 2; i < poly.length; i += 2) {
        path.lineTo(poly[i], poly[i + 1]);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  Widget build(BuildContext context) {
    final env = ref.watch(environmentProvider);
    final angleMode = ref.watch(settingsProvider.select((s) => s.angleMode));
    // `ans` only matters (and only triggers) if the body uses it.
    final usesAns = bodyUsesAns(widget.body) || ref.watch(graphUsesAnsProvider);
    final ans = usesAns
        ? ref.watch(historyProvider.select((h) => h.ans))
        : ref.read(historyProvider).ans;
    final functions = ref.watch(workspaceProvider.select((w) => w.functions));
    final span = miniGraphHalfSpan(
      body: widget.body,
      functions: functions,
      angleMode: angleMode,
    );
    final colors = VxColors.of(context);
    // A side effect in build, but without a need to rebuild: the
    // painter of the same frame reads the fresh picture (the key guards).
    _ensurePicture(
      _MiniKey(
        body: widget.body,
        color: widget.color,
        brightness: Theme.of(context).brightness,
        angleMode: angleMode,
        span: span,
        size: widget.size,
        env: env,
        // Irrelevant without `ans` in the body: a fixed value keeps the key.
        ans: usesAns ? ans : RationalValue.fromInt(0),
      ),
      colors,
    );
    return SizedBox(
      width: widget.size.width,
      height: widget.size.height,
      child: CustomPaint(painter: _MiniPainter(_picture)),
    );
  }
}

/// Everything the thumbnail depends on.
@immutable
final class _MiniKey {
  const _MiniKey({
    required this.body,
    required this.color,
    required this.brightness,
    required this.angleMode,
    required this.span,
    required this.size,
    required this.env,
    required this.ans,
  });

  final MathRow body;
  final Color color;
  final Brightness brightness;
  final AngleMode angleMode;
  final double span;
  final Size size;

  /// Variables and functions (a new object on every workspace change).
  final Environment env;

  /// Last result (a fixed 0 if the body does not use `ans`).
  final Value ans;

  @override
  bool operator ==(Object other) =>
      other is _MiniKey &&
      other.body == body &&
      other.color == color &&
      other.brightness == brightness &&
      other.angleMode == angleMode &&
      other.span == span &&
      other.size == size &&
      identical(other.env, env) &&
      other.ans == ans;

  @override
  int get hashCode =>
      Object.hash(body, color, brightness, angleMode, span, size, env, ans);
}

class _MiniPainter extends CustomPainter {
  const _MiniPainter(this.picture);

  final ui.Picture? picture;

  /// The curve ends at the edge of the graph: a steep function such as
  /// `6^x` leaves the fitted y range and would otherwise run on across
  /// the card and the screen.
  @override
  void paint(Canvas canvas, Size size) {
    final picture = this.picture;
    if (picture == null) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawPicture(picture)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _MiniPainter old) => old.picture != picture;
}
