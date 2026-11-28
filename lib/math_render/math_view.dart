import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/colors.dart';
import '../design/region.dart';
import 'hit_test.dart';
import 'layout.dart';
import 'math_style.dart';
import 'painter.dart';

export 'hit_test.dart' show caretRect, hitTest, tryCaretRect;

/// Number format for the chips of every [MathView] below it: the format
/// results are shown in, so a value reads the same as a result and as a
/// chip in the input or the history.
final class MathNumberFormat extends InheritedWidget {
  const MathNumberFormat({
    super.key,
    required this.format,
    required super.child,
  });

  /// Format of chip contents.
  final FormatSettings format;

  /// Format around [context] (`null` if none is set).
  static FormatSettings? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MathNumberFormat>()?.format;

  @override
  bool updateShouldNotify(MathNumberFormat oldWidget) {
    final a = format;
    final b = oldWidget.format;
    return a.mode != b.mode ||
        a.digits != b.digits ||
        a.separator != b.separator ||
        a.grouping != b.grouping ||
        a.preferFractions != b.preferFractions;
  }
}

/// Builds the [MathStyle] from theme, [MathNumberFormat] and locale.
///
/// [MathView] and the text width measurement of the editor view share
/// this construction (same style → same widths). Chip contents use the
/// number format around [context]; without one, the default format with
/// the decimal separator of the device region. [decimalSeparator] and
/// [preferFractions] override either.
MathStyle mathStyleOf(
  BuildContext context, {
  required double fontSize,
  Color? textColor,
  Color? secondaryColor,
  Color? tertiaryColor,
  Color? signalColor,
  Color? chipColor,
  String? decimalSeparator,
  bool? preferFractions,
}) {
  final colors = VxColors.of(context);
  final format = MathNumberFormat.maybeOf(context);
  return MathStyle(
    em: fontSize,
    text: textColor ?? colors.text1,
    secondary: secondaryColor ?? colors.text2,
    // Slot outlines and ghost parentheses are graphical objects that
    // carry meaning: `text3` (2.2:1 in the light theme) is too faint,
    // `keyPlaceholder` keeps ≥ 3:1 on the background (WCAG 1.4.11).
    tertiary: tertiaryColor ?? colors.keyPlaceholder,
    signal: signalColor ?? colors.signal,
    chipBackground: chipColor ?? colors.surface2,
    decimalSeparator:
        decimalSeparator ??
        format?.separator ??
        regionDecimalSeparator(regionLocaleOf(context)),
    preferFractions: preferFractions ?? format?.preferFractions ?? false,
    formatMode: format?.mode ?? NumberFormatMode.auto,
    formatDigits: format?.digits ?? 6,
    digitGrouping: format?.grouping ?? true,
  );
}

/// Renders a [MathRow] (concept 11.4).
///
/// Used for input (with [cursor]), history, lists and key labels.
/// Colors and separator come from theme/locale but can be overridden.
final class MathView extends LeafRenderObjectWidget {
  const MathView({
    super.key,
    required this.row,
    this.fontSize = 32,
    this.textColor,
    this.secondaryColor,
    this.tertiaryColor,
    this.signalColor,
    this.chipColor,
    this.decimalSeparator,
    this.preferFractions,
    this.activeSlot,
    this.cursor,
    this.showCaret = false,
    this.freshSlot,
    this.freshScale = 1.0,
    this.markedStructure,
    this.semantics = true,
  });

  final MathRow row;
  final double fontSize;
  final Color? textColor;
  final Color? secondaryColor;
  final Color? tertiaryColor;
  final Color? signalColor;
  final Color? chipColor;
  final String? decimalSeparator;
  final bool? preferFractions;
  final EditorPath? activeSlot;

  /// Cursor position (caret); `null` = read-only without a caret.
  final Cursor? cursor;

  /// Caret visible (the caller controls blinking, concept 7.4).
  final bool showCaret;

  /// Freshly inserted slot (appearance animation, concept 9.9).
  final EditorPath? freshSlot;

  /// Scale of [freshSlot] (0.8 → 1).
  final double freshScale;

  /// Structure marked for deletion ([EditorState.markedStructure],
  /// concept 7.5): filled with the signal color at 16 %.
  final EditorPath? markedStructure;

  /// Expose the spoken form of [row] ([toSpeech]) to screen readers.
  /// `false` where an ancestor already carries the label (editor, keys).
  final bool semantics;

  MathStyle _style(BuildContext context) => mathStyleOf(
    context,
    fontSize: fontSize,
    textColor: textColor,
    secondaryColor: secondaryColor,
    tertiaryColor: tertiaryColor,
    signalColor: signalColor,
    chipColor: chipColor,
    decimalSeparator: decimalSeparator,
    preferFractions: preferFractions,
  );

  @override
  RenderObject createRenderObject(BuildContext context) =>
      MathRenderObject(
          initialRow: row,
          initialStyle: _style(context),
          initialActiveSlot: activeSlot,
          initialCursor: cursor,
          initialShowCaret: showCaret,
          initialFreshSlot: freshSlot,
          initialFreshScale: freshScale,
        )
        ..markedStructure = markedStructure
        ..semantics = semantics;

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    final box = renderObject as MathRenderObject;
    box
      ..row = row
      ..style = _style(context)
      ..activeSlot = activeSlot
      ..cursor = cursor
      ..showCaret = showCaret
      ..freshSlot = freshSlot
      ..freshScale = freshScale
      ..markedStructure = markedStructure
      ..semantics = semantics;
  }
}

/// Render object of the [MathView]: layout, paint, optional caret.
///
/// [currentLayout] feeds hit test and scrolling of the editor view.
final class MathRenderObject extends RenderBox {
  MathRenderObject({
    required MathRow initialRow,
    required MathStyle initialStyle,
    required EditorPath? initialActiveSlot,
    required Cursor? initialCursor,
    required bool initialShowCaret,
    required EditorPath? initialFreshSlot,
    required double initialFreshScale,
  }) : _row = initialRow,
       _style = initialStyle,
       _activeSlot = initialActiveSlot,
       _cursor = initialCursor,
       _showCaret = initialShowCaret,
       _freshSlot = initialFreshSlot,
       _freshScale = initialFreshScale;

  MathRow _row;
  MathStyle _style;
  EditorPath? _activeSlot;
  Cursor? _cursor;
  bool _showCaret;
  EditorPath? _freshSlot;
  double _freshScale;
  final TextMeasureCache _cache = TextMeasureCache();
  RowLayout? _layout;

  /// Current layout (`null` before the first layout).
  RowLayout? get currentLayout => _layout;

  set row(MathRow value) {
    if (value == _row) return;
    _row = value;
    _layout = null;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  bool _semantics = true;

  set semantics(bool value) {
    if (value == _semantics) return;
    _semantics = value;
    markNeedsSemanticsUpdate();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    if (!_semantics) return;
    config
      ..label = toSpeech(_row)
      ..textDirection = TextDirection.ltr;
  }

  set style(MathStyle value) {
    if (value == _style) return;
    _style = value;
    _layout = null;
    markNeedsLayout();
  }

  set activeSlot(EditorPath? value) {
    if (value == _activeSlot) return;
    _activeSlot = value;
    _layout = null;
    markNeedsLayout();
  }

  set cursor(Cursor? value) {
    if (value == _cursor) return;
    _cursor = value;
    markNeedsPaint();
  }

  set showCaret(bool value) {
    if (value == _showCaret) return;
    _showCaret = value;
    markNeedsPaint();
  }

  set freshSlot(EditorPath? value) {
    if (value == _freshSlot) return;
    _freshSlot = value;
    markNeedsPaint();
  }

  EditorPath? _markedStructure;

  set markedStructure(EditorPath? value) {
    if (value == _markedStructure) return;
    _markedStructure = value;
    markNeedsPaint();
  }

  set freshScale(double value) {
    if (value == _freshScale) return;
    _freshScale = value;
    markNeedsPaint();
  }

  RowLayout _intrinsic() {
    final cached = _layout;
    if (cached != null) return cached;
    final fresh = layout(_row, _style, cache: _cache, activeSlot: _activeSlot);
    _layout = fresh;
    return fresh;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _intrinsic().box.width;

  @override
  double computeMaxIntrinsicWidth(double height) => _intrinsic().box.width;

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsic().box.height;

  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsic().box.height;

  @override
  void performLayout() {
    // Row, style and active slot reset [_layout]; a mere change of the
    // constraints (or a preceding intrinsic query) reuses it.
    final box = _intrinsic().box;
    size = constraints.constrain(Size(box.width, box.height));
  }

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final current = _layout;
    if (current == null) return;
    context.canvas.save();
    context.canvas.translate(offset.dx, offset.dy);
    paintLayout(
      context.canvas,
      current,
      cache: _cache,
      freshSlot: _freshSlot,
      freshScale: _freshScale,
      markedStructure: _markedStructure,
      markColor: _style.signal.withValues(alpha: MathMetrics.markOpacity),
    );
    final cursor = _cursor;
    if (cursor != null && _showCaret) {
      context.canvas.drawRect(
        caretRect(current, cursor),
        Paint()..color = _style.signal,
      );
    }
    context.canvas.restore();
  }
}
