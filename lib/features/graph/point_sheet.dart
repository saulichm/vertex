import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/region.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_sheet.dart';
import '../../keypad/vertex_keypad.dart';
import '../../l10n/src/app_localizations.dart';
import '../../model/viewport.dart';
import '../../state/active_editors.dart';
import '../../state/graph.dart';
import '../../state/numeric_fields.dart';
import '../../state/settings.dart';
import '../shared/number_text.dart';
import 'number_field.dart';

/// The x nearest to [near] at which [f] takes the value [y], `null` if
/// the curve does not reach it.
///
/// Searches `[xMin, xMax]` (the visible range) first and, without a hit
/// there, a range twenty times as wide around its middle: a value just
/// outside the screen is found, the view then moves to it. A curve
/// that only touches the value (the vertex of a parabola) counts.
double? xForY({
  required CompiledFn f,
  required double y,
  required double near,
  required double xMin,
  required double xMax,
  required double unitsPerPxX,
}) {
  if (!y.isFinite || !xMin.isFinite || !xMax.isFinite || !(xMin < xMax)) {
    return null;
  }
  double difference(double x) => f(x) - y;
  double? search(double lo, double hi, double unitsPerPx) {
    final center = near.isFinite ? near.clamp(lo, hi) : lo / 2 + hi / 2;
    double? best;
    for (final poi in findPois(
      f: difference,
      xMin: lo,
      xMax: hi,
      unitsPerPxX: unitsPerPx,
      centerX: center,
    )) {
      if (poi.type != PoiType.zero) continue;
      if (best == null || (poi.x - center).abs() < (best - center).abs()) {
        best = poi.x;
      }
    }
    return best;
  }

  final width = xMax - xMin;
  final middle = xMin / 2 + xMax / 2;
  return search(xMin, xMax, unitsPerPxX) ??
      search(middle - 10 * width, middle + 10 * width, unitsPerPxX * 20);
}

/// Opens "Point on f" (concept 8.3): x or y of the point on the
/// selected curve is typed with the numeric keypad.
///
/// The fields start with the point at ([x], [y]); [field] is the one
/// that is active (0 = x, 1 = y).
Future<void> showPointSheet(
  BuildContext context,
  WidgetRef ref, {
  required double x,
  double? y,
  int field = 0,
}) {
  final bounds = _visible(ref);
  ref.read(pointFieldsProvider.notifier)
    ..reset([
      bounds == null
          ? formatRangeBound(x, 0)
          : formatRangeBound(x, bounds.xMax - bounds.xMin),
      if (y == null)
        ''
      else
        bounds == null
            ? formatRangeBound(y, 0)
            : formatRangeBound(y, bounds.yMax - bounds.yMin),
    ])
    ..setActive(field);
  return VxSheet.show(
    context: context,
    builder: (_) => const _PointSheet(),
    detent: 0.7,
  );
}

/// Visible range of the graph (`null` before the canvas is laid out).
RangeBounds? _visible(WidgetRef ref) {
  final size = ref.read(graphCanvasSizeProvider);
  if (size.isEmpty) return null;
  return visibleRange(
    ref.read(graphViewportProvider) ?? ref.read(graphStandardViewportProvider),
    size,
    obscuredBottom: ref.read(graphObscuredBottomProvider),
  );
}

/// Why the entered coordinate was rejected.
enum _PointError { invalid, noY }

class _PointSheet extends ConsumerStatefulWidget {
  const _PointSheet();

  @override
  ConsumerState<_PointSheet> createState() => _PointSheetState();
}

class _PointSheetState extends ConsumerState<_PointSheet> {
  _PointError? _error;

  void _reject(_PointError error) {
    setState(() => _error = error);
    VxHaptics.play(VxHaptic.warning);
  }

  void _apply() {
    final fields = ref.read(pointFieldsProvider);
    final text = fields.fields[fields.active];
    final value = double.tryParse(text);
    if (value == null || !value.isFinite) {
      _reject(_PointError.invalid);
      return;
    }
    final selection = ref.read(graphSelectionProvider);
    final fn = ref.read(graphFunctionsProvider).compiled[selection.name];
    final bounds = _visible(ref);
    if (fn == null || bounds == null) {
      // The function is gone: nothing to move.
      Navigator.of(context).pop();
      return;
    }
    final GraphViewport viewport =
        ref.read(graphViewportProvider) ??
        ref.read(graphStandardViewportProvider);
    final double x;
    final int digits;
    if (fields.active == 0) {
      x = value;
      digits = _significantDigits(text);
    } else {
      final found = xForY(
        f: fn,
        y: value,
        near: selection.traceX ?? double.nan,
        xMin: bounds.xMin,
        xMax: bounds.xMax,
        unitsPerPxX: viewport.unitsPerPxX,
      );
      if (found == null) {
        _reject(_PointError.noY);
        return;
      }
      x = found;
      digits = 6;
    }
    ref.read(graphSelectionProvider.notifier).enterTrace(x, digits: digits);
    _reveal(x, fn(x), viewport, bounds);
    VxHaptics.play(VxHaptic.light);
    Navigator.of(context).pop();
  }

  /// Moves the view so that the point is in the middle of the visible
  /// range, if it is outside it. The zoom stays.
  void _reveal(double x, double y, GraphViewport viewport, RangeBounds bounds) {
    final inX = x >= bounds.xMin && x <= bounds.xMax;
    final inY = !y.isFinite || (y >= bounds.yMin && y <= bounds.yMax);
    if (inX && inY) return;
    final middleX = bounds.xMin / 2 + bounds.xMax / 2;
    final middleY = bounds.yMin / 2 + bounds.yMax / 2;
    ref
        .read(graphViewportProvider.notifier)
        .setViewport(
          viewport.copyWith(
            centerX: viewport.centerX + (x - middleX),
            centerY: y.isFinite ? viewport.centerY + (y - middleY) : null,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = VxColors.of(context);
    final state = ref.watch(pointFieldsProvider);
    final name = ref.watch(graphSelectionProvider.select((s) => s.name));
    final separator = resolveSeparator(
      ref.watch(settingsProvider),
      regionLocaleOf(context),
    );
    const labels = ['x', 'y'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.pointSheetTitle(name ?? ''), style: VxType.title),
          const SizedBox(height: VxTokens.space4),
          Text(
            l10n.pointSheetHint,
            style: VxType.body.copyWith(color: colors.text2),
          ),
          const SizedBox(height: VxTokens.space12),
          for (var i = 0; i < 2; i++) ...[
            if (i > 0) const SizedBox(height: VxTokens.space8),
            GraphNumberField(
              key: ValueKey('pointField:${labels[i]}'),
              label: labels[i],
              value: displayRangeBound(state.fields[i], separator),
              active: state.active == i,
              onTap: () {
                setState(() => _error = null);
                ref.read(pointFieldsProvider.notifier).setActive(i);
              },
            ),
          ],
          SizedBox(
            height: 28,
            child: _error != null
                ? Text(
                    _error == _PointError.noY
                        ? l10n.pointSheetNoY
                        : l10n.pointSheetInvalid,
                    style: VxType.body.copyWith(color: colors.error),
                  )
                : null,
          ),
          Expanded(
            child: VertexKeypad.numeric(
              target: EditorTarget.point,
              onConfirm: _apply,
            ),
          ),
        ],
      ),
    );
  }
}

/// Significant digits of the typed number [text] (canonical form), so
/// that the point card shows the x that was entered.
int _significantDigits(String text) => text
    .replaceAll(RegExp('[^0-9]'), '')
    .replaceFirst(RegExp('^0+'), '')
    .length;
