import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/colors.dart';
import '../design/region.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../l10n/src/app_localizations.dart';
import '../state/active_editors.dart';
import '../state/definitions.dart';
import '../state/key_action.dart';
import '../state/settings.dart';
import '../state/workspace.dart';
import 'dispatch.dart';
import 'layout_spec.dart';
import 'letter_picker_state.dart';
import 'vx_key.dart';

export 'letter_picker_state.dart' show LetterPickerMode;

/// Letter picker (`STO`/`RCL`): tapping a letter stores or inserts
/// immediately and closes the picker.
///
/// 3 rows × 8 columns of deck-shaped keys, so a cell is as high as a
/// deck key. Names that are already defined stand out (operator surface,
/// signal color) and say so to screen readers. The title with the mode
/// is shown by the toolbar ([KeyToolbar]).
final class LetterPicker extends ConsumerWidget {
  const LetterPicker({
    super.key,
    required this.mode,
    required this.onInsert,
    required this.onStore,
    required this.onClose,
  });

  final LetterPickerMode mode;
  final ValueChanged<String> onInsert;
  final ValueChanged<String> onStore;
  final VoidCallback onClose;

  /// Grid: 22 names and the close key.
  static const int columns = 8;
  static const int rows = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final workspace = ref.watch(workspaceProvider);
    final names = allowedDefinitionNames;

    Widget cell(int index) {
      if (index > names.length) return const SizedBox.shrink();
      if (index == names.length) {
        return VxKey(
          key: const ValueKey('letter:close'),
          spec: const KeySpec(
            id: 'letter:close',
            label: KeyLabel.text('✕'),
            kind: KeyKind.ghost,
          ),
          textStyle: VxType.keyFunction,
          onTap: onClose,
        );
      }
      final name = names[index];
      final defined =
          workspace.variables.containsKey(name) ||
          workspace.functions.containsKey(name);
      return VxKey(
        key: ValueKey('letter:$name'),
        spec: KeySpec(
          id: 'letter:$name',
          label: KeyLabel.text(name, italic: true),
          kind: defined ? KeyKind.op : KeyKind.deck,
        ),
        semanticLabel: defined ? l10n.speechLetterDefined(name) : name,
        textStyle: VxType.keyFunction.copyWith(
          color: defined ? colors.signal : colors.text1,
        ),
        onTap: () =>
            mode == LetterPickerMode.insert ? onInsert(name) : onStore(name),
      );
    }

    return ColoredBox(
      color: colors.bg,
      child: Column(
        children: [
          for (var row = 0; row < rows; row++) ...[
            if (row > 0) const SizedBox(height: VxTokens.keyGap),
            Expanded(
              child: Row(
                children: [
                  for (var col = 0; col < columns; col++) ...[
                    if (col > 0) const SizedBox(width: VxTokens.space4),
                    Expanded(child: cell(row * columns + col)),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Constant picker as a bottom sheet (Std page `CONST`).
///
/// Lists the physical constants (symbol + name + value); a tap inserts
/// the value as a chip into the editor of the keypad around [context].
Future<void> showConstantsSheet(BuildContext context) {
  final target = EditorScope.maybeOf(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => _ConstantsSheet(target: target),
  );
}

/// Mathematical constants as editable, unrounded expressions (inserted
/// into the editor of the keypad around [context]).
Future<void> showMathConstantsSheet(BuildContext context) {
  final target = EditorScope.maybeOf(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => _ConstantsSheet(target: target, mathematical: true),
  );
}

final class _ConstantsSheet extends ConsumerWidget {
  const _ConstantsSheet({required this.target, this.mathematical = false});

  /// Editor of the keypad that opened the sheet (the sheet itself sits
  /// outside that keypad).
  final EditorTarget? target;

  final bool mathematical;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        // Scrollable: 7 rows do not fit into small/landscape sheets.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Text(
                  mathematical ? l10n.mathConstTitle : l10n.constTitle,
                  style: VxType.title.copyWith(color: colors.text1),
                ),
              ),
              if (mathematical)
                for (final c in _mathConstants(l10n))
                  _MathConstantRow(
                    constant: c,
                    onPick: () {
                      final row = (fromLinear(
                        c.linear,
                      ) as Ok<MathRow, MathError>).value;
                      // A composite value stays one operand, also directly
                      // after a digit or before a power.
                      final atom = row.length == 1
                          ? row
                          : MathRow([ParenNode(content: row)]);
                      Navigator.of(context).pop();
                      dispatchKeyAction(
                        ref,
                        InsertExpressionAction(atom),
                        target: target,
                      );
                    },
                  )
              else
                for (final c in PhysicalConstants.all)
                  _ConstantRow(
                    constant: c,
                    onPick: () {
                      Navigator.of(context).pop();
                      dispatchKeyAction(
                        ref,
                        InsertChipAction(c.value),
                        target: target,
                      );
                    },
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _MathConstant = ({
  String id,
  String symbol,
  String name,
  String linear,
  String formula,
});

List<_MathConstant> _mathConstants(AppLocalizations l10n) => [
  (id: 'pi', symbol: 'π', name: l10n.mathConstPi, linear: 'pi', formula: 'π'),
  (id: 'e', symbol: 'e', name: l10n.mathConstE, linear: 'e', formula: 'e'),
  (
    id: 'tau',
    symbol: 'τ',
    name: l10n.mathConstTau,
    linear: '2*pi',
    formula: '2π',
  ),
  (
    id: 'phi',
    symbol: 'φ',
    name: l10n.mathConstPhi,
    linear: '(1+sqrt(5))/2',
    formula: '(1 + √5) / 2',
  ),
  (
    id: 'sqrt2',
    symbol: '√2',
    name: l10n.mathConstRoot(2),
    linear: 'sqrt(2)',
    formula: '√2',
  ),
  (
    id: 'sqrt3',
    symbol: '√3',
    name: l10n.mathConstRoot(3),
    linear: 'sqrt(3)',
    formula: '√3',
  ),
  (
    id: 'ln2',
    symbol: 'ln 2',
    name: l10n.mathConstLog(2),
    linear: 'ln(2)',
    formula: 'ln(2)',
  ),
  (
    id: 'ln10',
    symbol: 'ln 10',
    name: l10n.mathConstLog(10),
    linear: 'ln(10)',
    formula: 'ln(10)',
  ),
];

final class _MathConstantRow extends StatelessWidget {
  const _MathConstantRow({required this.constant, required this.onPick});

  final _MathConstant constant;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return InkWell(
      key: ValueKey('mathconst:${constant.id}'),
      onTap: onPick,
      borderRadius: BorderRadius.circular(VxTokens.radiusChip),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: Text(
                constant.symbol,
                style: VxType.body.copyWith(color: colors.text1),
              ),
            ),
            Expanded(
              child: Text(
                constant.name,
                maxLines: 2,
                style: VxType.body.copyWith(color: colors.text2),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              constant.formula,
              style: VxType.body.copyWith(color: colors.text1),
            ),
          ],
        ),
      ),
    );
  }
}

final class _ConstantRow extends ConsumerWidget {
  const _ConstantRow({required this.constant, required this.onPick});

  final PhysicalConstant constant;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final settings = ref.watch(settingsProvider);
    final locale = regionLocaleOf(context);
    // Chips always show decimal (exact input value); the base only
    // applies to results.
    final value =
        Formatter.format(
          constant.value,
          displayFormat(settings, locale, radix: 10),
        ).toDisplayString(
          separator: resolveSeparator(settings, locale),
          grouping: false,
          includeEquality: false,
        );
    return InkWell(
      key: ValueKey('constrow:${constant.id}'),
      onTap: onPick,
      borderRadius: BorderRadius.circular(VxTokens.radiusChip),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Text(
              constant.symbol,
              style: VxType.body.copyWith(
                color: colors.text1,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                constant.name,
                style: VxType.body.copyWith(color: colors.text2),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '$value ${constant.unit}',
              style: VxType.body.copyWith(color: colors.text1),
            ),
          ],
        ),
      ),
    );
  }
}
