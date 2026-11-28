import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_popover.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/areas.dart';
import '../../state/editor_notifier.dart';
import '../shared/number_text.dart';
import 'point_sheet.dart';

/// Point card model (concept 8.3): display and action data.
///
/// 6 significant digits are displayed ([xDisplay]/[yDisplay]); the full
/// doubles are copied and inserted ([insertX]/[insertY]).
@immutable
final class PointCardModel {
  const PointCardModel({
    required this.title,
    required this.xDisplay,
    this.yDisplay,
    this.undefinedText,
    required this.copyText,
    required this.insertX,
    this.insertY,
  });

  /// Title (POI type or function name).
  final String title;

  /// x display (6 digits; rounded to pixels while tracing).
  final String xDisplay;

  /// y display (`null` = undefined).
  final String? yDisplay;

  /// Undefined text (`null` if defined).
  final String? undefinedText;

  /// Copy text "(x │ y)" (empty if undefined).
  final String copyText;

  /// Full values for inserting.
  final double insertX;
  final double? insertY;

  /// `true` if the function value is defined.
  bool get defined => yDisplay != null;
}

/// Trace x as shown on the card: [x] rounded to the largest power of ten
/// that is not coarser than one pixel ([unitsPerPx]).
///
/// A short decimal (`1.41` instead of `1.4137500000000001`) that still
/// names the pixel under the finger. The trace point, the card, copy
/// and insert all use this one value, and y is evaluated at it, so the
/// displayed pair is a point of the curve.
double traceDisplayX(double x, double unitsPerPx) {
  if (!x.isFinite || !(unitsPerPx > 0) || !unitsPerPx.isFinite) return x;
  final exponent = (math.log(unitsPerPx) / math.ln10).floor();
  final step = math.pow(10.0, exponent).toDouble();
  var rounded = (x / step).roundToDouble() * step;
  if (!rounded.isFinite) return x;
  // Remove the dust of the multiplication (0.30000000000000004).
  if (exponent < 0 && exponent >= -20) {
    rounded = double.parse(rounded.toStringAsFixed(-exponent));
  }
  return rounded == 0 ? 0.0 : rounded;
}

/// Builds the point card [PointCardModel] (pure, testable).
///
/// [x] and [y] are the pair to show; while tracing, the caller passes
/// [traceDisplayX] and the function value there. [y] = NaN reports "not
/// defined". [xStep] (the trace step, see [traceDisplayX]) keeps enough
/// digits to tell neighbouring trace positions apart far from the
/// origin; without it x gets 6 significant digits. [xDigits] sets the
/// digits of an entered x and overrides both.
///
/// [pixelUnitsY] (units per pixel in y) detects rounding residue: a
/// magnitude below a millionth of a pixel counts as 0, such as
/// `sin(180°)` = 1.2×10⁻¹⁶. Zooming in that far shows the value again.
PointCardModel pointCardModel({
  required String title,
  required double x,
  required double y,
  required String Function(String xDisplay) undefinedText,
  required String separator,
  double? xStep,
  int? xDigits,
  double? pixelUnitsY,
}) {
  var digits = 6;
  if (xDigits != null) {
    digits = xDigits.clamp(6, 15);
  } else if (xStep != null &&
      xStep > 0 &&
      xStep.isFinite &&
      x != 0 &&
      x.isFinite) {
    final needed = (math.log(x.abs() / xStep) / math.ln10).floor() + 1;
    digits = needed.clamp(6, 15);
  }
  final xDisplay = Formatter.formatDoubleSig(
    x,
    digits,
  ).replaceAll('.', separator);
  if (!y.isFinite) {
    return PointCardModel(
      title: title,
      xDisplay: xDisplay,
      undefinedText: undefinedText(xDisplay),
      copyText: '',
      insertX: x,
    );
  }
  final uy = pixelUnitsY;
  final noise =
      uy != null && uy > 0 && uy.isFinite && y.abs() < uy * _noiseFraction;
  final yd = noise ? 0.0 : y;
  return PointCardModel(
    title: title,
    xDisplay: xDisplay,
    yDisplay: _sig6(yd, separator),
    copyText:
        '(${fullDouble(x, separator)} \u2502 ${fullDouble(yd, separator)})',
    insertX: x,
    insertY: yd,
  );
}

/// Fraction of a pixel below which a y value counts as rounding residue.
const double _noiseFraction = 1e-6;

/// 6 significant digits with [separator].
String _sig6(double v, String separator) =>
    Formatter.formatDoubleSig(v, 6).replaceAll('.', separator);

/// POI title (concept 8.3: type as title).
String poiTitle(AppLocalizations l10n, Poi poi) => switch (poi.type) {
  PoiType.zero => l10n.poiZero,
  PoiType.minimum => l10n.poiMinimum,
  PoiType.maximum => l10n.poiMaximum,
  PoiType.intersection => l10n.poiIntersection(poi.other ?? ''),
  PoiType.yIntercept => l10n.poiYIntercept,
};

/// Point card above the trace/POI point (concept 8.3).
///
/// Floats 16 dp above [anchor] and avoids the edges (its own layout
/// pass, no jumping). Consumes taps (opaque) so the canvas below does
/// not start a gesture.
class PointCard extends ConsumerWidget {
  const PointCard({
    super.key,
    required this.anchor,
    required this.canvasSize,
    required this.model,
    this.controlsSize = Size.zero,
    this.avoid = const [],
  });

  /// Other points of interest on the canvas (canvas coordinates). The
  /// card prefers a side of its point where it covers none of them.
  final List<Offset> avoid;

  /// Anchor point in canvas coordinates.
  final Offset anchor;

  /// Canvas size (limits for avoiding edges).
  final Size canvasSize;

  /// Area at the top right occupied by buttons. The card avoids it,
  /// otherwise it would lie under "Reset view" and the menu.
  final Size controlsSize;

  final PointCardModel model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return CustomSingleChildLayout(
      delegate: _CardLayout(
        anchor: anchor,
        canvasSize: canvasSize,
        controlsSize: controlsSize,
        avoid: avoid,
      ),
      // Content width (capped): otherwise the column would take the
      // full canvas width and break the avoidance calculation.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: IntrinsicWidth(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: Container(
              // With buttons: their invisible hit margin (4 dp) takes
              // part of the bottom padding, the look stays.
              padding: const EdgeInsets.fromLTRB(
                VxTokens.space12,
                VxTokens.space12,
                VxTokens.space12,
                VxTokens.space8,
              ),
              decoration: BoxDecoration(
                color: colors.surface1,
                borderRadius: BorderRadius.circular(VxTokens.radiusSnackbar),
                border: Border.all(color: colors.hairline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    model.title,
                    style: VxType.label.copyWith(color: colors.text1),
                  ),
                  const SizedBox(height: VxTokens.space4),
                  Text(
                    model.defined
                        ? '(${model.xDisplay} \u2502 ${model.yDisplay})'
                        : model.undefinedText ?? '',
                    style: VxType.body.copyWith(
                      color: colors.text1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: VxTokens.space4),
                  Transform.translate(
                    offset: const Offset(-_CardButton.hitMargin, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (model.defined) ...[
                          _CardButton(
                            key: const ValueKey('pointCard:copy'),
                            icon: VxIconKind.copy,
                            semantic: l10n.pointCardCopy,
                            onTap: () => _copy(context, ref),
                          ),
                          // Own context: the popover anchors at the button (the card
                          // context spans the whole canvas).
                          Builder(
                            builder: (buttonContext) => _CardButton(
                              key: const ValueKey('pointCard:insert'),
                              icon: VxIconKind.insert,
                              semantic: l10n.pointCardInsert,
                              onTap: () => _insert(context, ref, model.insertX),
                              onLongPress: () =>
                                  _insertChoice(buttonContext, ref),
                            ),
                          ),
                        ],
                        // Also where the function is not defined: another
                        // x can be entered.
                        _CardButton(
                          key: const ValueKey('pointCard:enter'),
                          icon: VxIconKind.pencil,
                          semantic: l10n.pointCardEnter,
                          onTap: () {
                            VxHaptics.play(VxHaptic.light);
                            showPointSheet(
                              context,
                              ref,
                              x: model.insertX,
                              y: model.insertY,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    VxHaptics.play(VxHaptic.light);
    await Clipboard.setData(ClipboardData(text: model.copyText));
    if (context.mounted) {
      VxSnackbar.show(context, text: AppLocalizations.of(context).copiedToast);
    }
  }

  /// Inserts a value chip and switches to the calculator (concept 8.3).
  void _insert(BuildContext context, WidgetRef ref, double value) {
    VxHaptics.play(VxHaptic.light);
    ref
        .read(calculatorEditorProvider.notifier)
        .insertValueChip(RealValue(value));
    ref.read(activeAreaProvider.notifier).showCalculator();
  }

  /// Long-press choice of x or y (concept 8.3).
  void _insertChoice(BuildContext context, WidgetRef ref) {
    VxHaptics.play(VxHaptic.medium);
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final l10n = AppLocalizations.of(context);
    final y = model.insertY;
    VxPopover.show<void>(
      context: context,
      anchor: anchor,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ChoiceRow(
            label: l10n.pointCardInsertX,
            onTap: () {
              Navigator.of(context).pop();
              _insert(context, ref, model.insertX);
            },
          ),
          if (y != null)
            _ChoiceRow(
              label: l10n.pointCardInsertY,
              onTap: () {
                Navigator.of(context).pop();
                _insert(context, ref, y);
              },
            ),
        ],
      ),
    );
  }
}

/// Positions the card 16 dp above the anchor, avoiding edges.
class _CardLayout extends SingleChildLayoutDelegate {
  const _CardLayout({
    required this.anchor,
    required this.canvasSize,
    required this.controlsSize,
    this.avoid = const [],
  });

  final Offset anchor;
  final Size canvasSize;
  final Size controlsSize;
  final List<Offset> avoid;

  @override
  Size getSize(BoxConstraints constraints) => canvasSize;

  /// The card takes its content size (capped by its own max width) even
  /// on a canvas smaller than that: squeezing it would overflow inside.
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      const BoxConstraints();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Defensive upper limits (tiny canvas): clamp would otherwise need
    // lower ≤ upper limit.
    final maxX = math.max(
      VxTokens.space8,
      size.width - childSize.width - VxTokens.space8,
    );
    final maxY = math.max(
      VxTokens.space8,
      size.height - childSize.height - VxTokens.space8,
    );
    final controls = Rect.fromLTRB(
      size.width - controlsSize.width,
      0,
      size.width,
      controlsSize.height,
    );
    Offset place(double x, double y) {
      x = x.clamp(VxTokens.space8, maxX);
      y = y.clamp(VxTokens.space8, maxY);
      // Buttons at the top right: move left if there is room, otherwise
      // below the buttons.
      if (!controlsSize.isEmpty &&
          (Offset(x, y) & childSize).overlaps(controls)) {
        final left = controls.left - childSize.width;
        if (left >= VxTokens.space8) {
          x = left;
        } else {
          y = controls.bottom.clamp(VxTokens.space8, maxY);
        }
      }
      return Offset(x, y);
    }

    final centeredX = anchor.dx - childSize.width / 2;
    final centeredY = anchor.dy - childSize.height / 2;
    final above = anchor.dy - VxTokens.space16 - childSize.height;
    final below = anchor.dy + VxTokens.space16;
    // Preferred: above the point (below if there is no room). The
    // other sides only serve to keep neighbouring POIs uncovered.
    final candidates = [
      place(centeredX, above < VxTokens.space8 ? below : above),
      if (avoid.isNotEmpty) ...[
        place(centeredX, above < VxTokens.space8 ? above : below),
        place(anchor.dx + VxTokens.space16, centeredY),
        place(anchor.dx - VxTokens.space16 - childSize.width, centeredY),
      ],
    ];
    var best = candidates.first;
    var bestCovered = -1;
    for (final candidate in candidates) {
      final rect = (candidate & childSize).inflate(VxTokens.space4);
      // Never on top of the selected point itself, if avoidable.
      var covered = rect.contains(anchor) ? avoid.length + 1 : 0;
      for (final point in avoid) {
        if (rect.contains(point)) covered++;
      }
      if (bestCovered < 0 || covered < bestCovered) {
        best = candidate;
        bestCovered = covered;
      }
    }
    return best;
  }

  @override
  bool shouldRelayout(covariant _CardLayout old) =>
      old.anchor != anchor ||
      old.canvasSize != canvasSize ||
      old.controlsSize != controlsSize ||
      !listEquals(old.avoid, avoid);
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    super.key,
    required this.icon,
    required this.semantic,
    required this.onTap,
    this.onLongPress,
  });

  final VxIconKind icon;
  final String semantic;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Invisible margin around the 36 dp button: hit area 44 dp.
  static const double hitMargin = 4;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      label: semantic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(hitMargin),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(VxTokens.radiusDeckKey),
            ),
            child: VxIcon(icon, size: 20, color: colors.text1),
          ),
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
              child: Text(
                label,
                style: VxType.body.copyWith(color: colors.text1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
