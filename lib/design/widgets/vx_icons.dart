import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Custom line icons.
///
/// Thin geometric strokes (1.8 dp, round) on a 24 grid, matching the
/// "precision instrument" language. Color via [color].
final class VxIcon extends StatelessWidget {
  /// Creates the icon [icon] in [color] ([size] 20).
  const VxIcon(this.icon, {super.key, this.size = 20, this.color});

  /// Icon kind.
  final VxIconKind icon;

  /// Edge length.
  final double size;

  /// Stroke color (`null` = IconTheme).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      key: ValueKey('icon:${icon.name}'),
      size: Size.square(size),
      painter: _IconPainter(
        icon,
        color ?? IconTheme.of(context).color ?? Colors.black,
      ),
    );
  }
}

/// Available icons.
enum VxIconKind {
  /// Visible (eye).
  eye,

  /// Hidden (eye, struck through).
  eyeOff,

  /// Gear (settings).
  gear,

  /// Close (X).
  x,

  /// Chevron left.
  caretLeft,

  /// Chevron right.
  caretRight,

  /// Plus.
  plus,

  /// Minus.
  minus,

  /// Check mark.
  check,

  /// Trash can.
  trash,

  /// House (reset view).
  home,

  /// Three dots (menu).
  more,

  /// Warning triangle (error).
  warning,

  /// Copy (two sheets).
  copy,

  /// Insert (arrow up-right).
  insert,

  /// Pencil (enter a value).
  pencil,
}

/// Paints [VxIconKind] on a 24 grid.
class _IconPainter extends CustomPainter {
  const _IconPainter(this.kind, this.color);

  final VxIconKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Offset p(double x, double y) => Offset(x * s, y * s);
    switch (kind) {
      case VxIconKind.eye:
        canvas.drawPath(
          Path()
            ..moveTo(p(2, 12).dx, p(2, 12).dy)
            ..cubicTo(6 * s, 5.5 * s, 18 * s, 5.5 * s, 22 * s, 12 * s)
            ..cubicTo(18 * s, 18.5 * s, 6 * s, 18.5 * s, 2 * s, 12 * s)
            ..close(),
          paint,
        );
        canvas.drawCircle(p(12, 12), 3 * s, paint);
      case VxIconKind.eyeOff:
        canvas.drawPath(
          Path()
            ..moveTo(3 * s, 3 * s)
            ..lineTo(21 * s, 21 * s),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(2 * s, 12 * s)
            ..cubicTo(6 * s, 5.5 * s, 18 * s, 5.5 * s, 22 * s, 12 * s)
            ..cubicTo(18 * s, 18.5 * s, 6 * s, 18.5 * s, 2 * s, 12 * s)
            ..close(),
          paint,
        );
      case VxIconKind.gear:
        canvas.drawCircle(p(12, 12), 3.2 * s, paint);
        canvas.drawCircle(p(12, 12), 7.5 * s, paint);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(
              12 * s + 7.5 * s * math.cos(a),
              12 * s + 7.5 * s * math.sin(a),
            ),
            Offset(
              12 * s + 10 * s * math.cos(a),
              12 * s + 10 * s * math.sin(a),
            ),
            paint,
          );
        }
      case VxIconKind.x:
        canvas.drawLine(p(6, 6), p(18, 18), paint);
        canvas.drawLine(p(18, 6), p(6, 18), paint);
      case VxIconKind.caretLeft:
        canvas.drawPath(
          Path()
            ..moveTo(15 * s, 5 * s)
            ..lineTo(8.5 * s, 12 * s)
            ..lineTo(15 * s, 19 * s),
          paint,
        );
      case VxIconKind.caretRight:
        canvas.drawPath(
          Path()
            ..moveTo(9 * s, 5 * s)
            ..lineTo(15.5 * s, 12 * s)
            ..lineTo(9 * s, 19 * s),
          paint,
        );
      case VxIconKind.plus:
        canvas.drawLine(p(12, 5), p(12, 19), paint);
        canvas.drawLine(p(5, 12), p(19, 12), paint);
      case VxIconKind.minus:
        canvas.drawLine(p(5, 12), p(19, 12), paint);
      case VxIconKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(4.5 * s, 12.5 * s)
            ..lineTo(10 * s, 18 * s)
            ..lineTo(19.5 * s, 6.5 * s),
          paint,
        );
      case VxIconKind.trash:
        canvas.drawLine(p(4, 6.5), p(20, 6.5), paint);
        canvas.drawLine(p(9.5, 6.5), p(9.5, 4.5), paint);
        canvas.drawLine(p(14.5, 6.5), p(14.5, 4.5), paint);
        canvas.drawLine(p(9.5, 4.5), p(14.5, 4.5), paint);
        canvas.drawPath(
          Path()
            ..moveTo(6.5 * s, 6.5 * s)
            ..lineTo(8 * s, 20 * s)
            ..lineTo(16 * s, 20 * s)
            ..lineTo(17.5 * s, 6.5 * s),
          paint,
        );
        canvas.drawLine(p(10.5, 10), p(10.2, 16.5), paint);
        canvas.drawLine(p(13.5, 10), p(13.8, 16.5), paint);
      case VxIconKind.home:
        canvas.drawPath(
          Path()
            ..moveTo(4 * s, 11 * s)
            ..lineTo(12 * s, 4.5 * s)
            ..lineTo(20 * s, 11 * s)
            ..moveTo(6.5 * s, 9.5 * s)
            ..lineTo(6.5 * s, 19.5 * s)
            ..lineTo(17.5 * s, 19.5 * s)
            ..lineTo(17.5 * s, 9.5 * s),
          paint,
        );
      case VxIconKind.more:
        final dot = Paint()..color = color;
        canvas.drawCircle(p(5.5, 12), 1.5 * s, dot);
        canvas.drawCircle(p(12, 12), 1.5 * s, dot);
        canvas.drawCircle(p(18.5, 12), 1.5 * s, dot);
      case VxIconKind.warning:
        canvas.drawPath(
          Path()
            ..moveTo(12 * s, 4 * s)
            ..lineTo(21 * s, 19.5 * s)
            ..lineTo(3 * s, 19.5 * s)
            ..close(),
          paint,
        );
        canvas.drawLine(p(12, 9.5), p(12, 13.5), paint);
        canvas.drawCircle(p(12, 16.5), 0.9 * s, Paint()..color = color);
      case VxIconKind.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(8 * s, 8 * s, 20 * s, 20 * s),
            Radius.circular(2 * s),
          ),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(16 * s, 8 * s)
            ..lineTo(16 * s, 6 * s)
            ..lineTo(6 * s, 6 * s)
            ..lineTo(6 * s, 16 * s)
            ..lineTo(8 * s, 16 * s),
          paint,
        );
      case VxIconKind.insert:
        canvas.drawLine(p(6, 18), p(18, 6), paint);
        canvas.drawPath(
          Path()
            ..moveTo(9.5 * s, 6 * s)
            ..lineTo(18 * s, 6 * s)
            ..lineTo(18 * s, 14.5 * s),
          paint,
        );
      case VxIconKind.pencil:
        canvas.drawPath(
          Path()
            ..moveTo(5 * s, 19 * s)
            ..lineTo(5 * s, 15.5 * s)
            ..lineTo(15.5 * s, 5 * s)
            ..lineTo(19 * s, 8.5 * s)
            ..lineTo(8.5 * s, 19 * s)
            ..close(),
          paint,
        );
        canvas.drawLine(p(13, 7.5), p(16.5, 11), paint);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.kind != kind || old.color != color;
}
