import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Opens "Custom range" (concept 8.2): x/y min/max input with the
/// numeric keypad. Initializes the fields from the visible part of the
/// current viewport.
Future<void> showRangeSheet(BuildContext context, WidgetRef ref) {
  final fields = ref.read(rangeFieldsProvider.notifier);
  final size = ref.read(graphCanvasSizeProvider);
  final stored = ref.read(graphViewportProvider);
  final bounds = visibleRange(
    stored ?? ref.read(graphStandardViewportProvider),
    size,
    obscuredBottom: ref.read(graphObscuredBottomProvider),
  );
  fields.reset([
    formatRangeBound(bounds.xMin, bounds.xMax - bounds.xMin),
    formatRangeBound(bounds.xMax, bounds.xMax - bounds.xMin),
    formatRangeBound(bounds.yMin, bounds.yMax - bounds.yMin),
    formatRangeBound(bounds.yMax, bounds.yMax - bounds.yMin),
  ]);
  return VxSheet.show(
    context: context,
    builder: (_) => const _RangeSheet(),
    detent: 0.78,
  );
}

/// Why the entered range was rejected.
enum _RangeError { order, limits }

class _RangeSheet extends ConsumerStatefulWidget {
  const _RangeSheet();

  @override
  ConsumerState<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends ConsumerState<_RangeSheet> {
  _RangeError? _error;

  void _apply() {
    final fields = ref.read(rangeFieldsProvider).fields;
    final values = fields.map(double.tryParse).toList();
    void reject(_RangeError error) {
      setState(() => _error = error);
      VxHaptics.play(VxHaptic.warning);
    }

    final ok =
        values.every((v) => v != null && v.isFinite) &&
        values[0]! < values[1]! &&
        values[2]! < values[3]!;
    if (!ok) {
      reject(_RangeError.order);
      return;
    }
    final size = ref.read(graphCanvasSizeProvider);
    if (!size.isEmpty) {
      final viewport = viewportForRange(
        (
          xMin: values[0]!,
          xMax: values[1]!,
          yMin: values[2]!,
          yMax: values[3]!,
        ),
        size,
        obscuredBottom: ref.read(graphObscuredBottomProvider),
      );
      if (viewport == null) {
        // Would be clamped to the zoom limits: say so instead of
        // silently showing another range.
        reject(_RangeError.limits);
        return;
      }
      ref.read(graphViewportProvider.notifier).setViewport(viewport);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = VxColors.of(context);
    final state = ref.watch(rangeFieldsProvider);
    final separator = resolveSeparator(
      ref.watch(settingsProvider),
      regionLocaleOf(context),
    );
    final labels = [
      l10n.graphRangeXMin,
      l10n.graphRangeXMax,
      l10n.graphRangeYMin,
      l10n.graphRangeYMax,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.graphRangeTitle, style: VxType.title),
          const SizedBox(height: VxTokens.space12),
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(height: VxTokens.space8),
            GraphNumberField(
              label: labels[i],
              value: displayRangeBound(state.fields[i], separator),
              active: state.active == i,
              onTap: () {
                setState(() => _error = null);
                ref.read(rangeFieldsProvider.notifier).setActive(i);
              },
            ),
          ],
          SizedBox(
            height: 28,
            child: _error != null
                ? Text(
                    _error == _RangeError.limits
                        ? l10n.graphRangeLimits
                        : l10n.graphRangeInvalid,
                    style: VxType.body.copyWith(color: colors.error),
                  )
                : null,
          ),
          Expanded(
            child: VertexKeypad.numeric(
              target: EditorTarget.range,
              onConfirm: _apply,
            ),
          ),
        ],
      ),
    );
  }
}
