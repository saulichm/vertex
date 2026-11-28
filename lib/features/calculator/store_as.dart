import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/motion.dart';
import '../../design/region.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_popover.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/definitions.dart';
import '../../state/history.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';

/// UC7: long-press the result → "Save as variable" → name → done.
///
/// [position] is the global press position (menu anchor).
Future<void> storeResultAsVariable(
  BuildContext context,
  WidgetRef ref,
  HistoryEntry entry,
  Offset position,
) async {
  final result = entry.result;
  if (result == null) return;
  VxHaptics.play(VxHaptic.medium);
  final anchor = Rect.fromCenter(center: position, width: 1, height: 1);
  final action = await VxPopover.show<_ResultAction>(
    context: context,
    anchor: anchor,
    semanticLabel: MaterialLocalizations.of(context).popupMenuLabel,
    builder: (context) => const _ResultMenu(),
  );
  if (action == null || !context.mounted) return;
  if (action == _ResultAction.copy) {
    final settings = ref.read(numberSettingsProvider);
    final text = fullValueText(
      result,
      displayFormat(settings, regionLocaleOf(context)),
    );
    final copied = AppLocalizations.of(context).copiedToast;
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) VxSnackbar.show(context, text: copied);
    return;
  }
  final workspace = ref.read(workspaceProvider);
  final proposal = firstFreeName(workspace, varProposalOrder);
  final used = <String>{
    ...workspace.variables.keys,
    ...workspace.functions.keys,
  };
  final name = await showVariableNamePicker(
    context,
    proposal: proposal,
    used: used,
  );
  if (name == null || !context.mounted) return;
  final written = ref
      .read(workspaceProvider.notifier)
      .define(NewVariable(name: name, source: entry.input, value: result));
  // A variable with a name is always written.
  if (written is! Defined) return;
  VxHaptics.play(VxHaptic.light);
  final l10n = AppLocalizations.of(context);
  // The snackbar outlives the history card: undo must not use its `ref`.
  final container = ProviderScope.containerOf(context, listen: false);
  if (written.replaced) {
    final old = written.replacedVariable?.value;
    VxSnackbar.show(
      context,
      text: old == null
          ? l10n.snackOverrideFunc(name)
          : l10n.snackOverrideVar(name, _plain(ref, context, old)),
      actionLabel: l10n.actionUndo,
      onAction: () {
        VxHaptics.play(VxHaptic.light);
        container
            .read(workspaceProvider.notifier)
            .restoreDefinition(
              name,
              variable: written.replacedVariable,
              function: written.replacedFunction,
            );
      },
    );
  } else {
    VxSnackbar.show(context, text: l10n.snackSavedAs(name));
  }
}

/// Single-line value without `=`/`≈` (snackbar).
String _plain(WidgetRef ref, BuildContext context, Value value) {
  final settings = ref.read(settingsProvider);
  final locale = regionLocaleOf(context);
  return Formatter.format(
    value,
    displayFormat(settings, locale),
  ).toDisplayString(
    separator: resolveSeparator(settings, locale),
    grouping: settings.digitGrouping,
    includeEquality: false,
  );
}

/// Full value of [value] as plain text (clipboard).
///
/// The display rounds to 12 digits: a large exact integer appears as
/// `≈ 1×10³⁸`. Here an exact value keeps every digit (integer, or
/// `numerator/denominator`); an approximate value is what the display
/// shows, without grouping. ASCII minus, so it pastes anywhere.
String fullValueText(Value value, FormatSettings format) {
  final String text;
  if (value is RationalValue) {
    text = value.isInteger ? '${value.num}' : '${value.num}/${value.den}';
  } else {
    text = Formatter.format(value, format).toDisplayString(
      separator: format.separator,
      grouping: false,
      includeEquality: false,
    );
  }
  return text.replaceAll('−', '-');
}

/// Entries of the result menu.
enum _ResultAction { store, copy }

/// Context menu of a result (concept 6.8, UC7): save as a variable or
/// copy the full value.
class _ResultMenu extends StatelessWidget {
  const _ResultMenu();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MenuEntry(
          label: l10n.storeAsVariable,
          onTap: () => Navigator.of(context).pop(_ResultAction.store),
        ),
        _MenuEntry(
          label: l10n.copyFullValue,
          onTap: () => Navigator.of(context).pop(_ResultAction.copy),
        ),
      ],
    );
  }
}

class _MenuEntry extends StatelessWidget {
  const _MenuEntry({required this.label, required this.onTap});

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
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VxTokens.space16,
            vertical: VxTokens.space12,
          ),
          child: Text(label, style: VxType.body.copyWith(color: colors.text1)),
        ),
      ),
    );
  }
}

/// Asks for a variable name in a centered dialog (UC7).
///
/// A tap on a letter returns it; [proposal] is highlighted, names in
/// [used] are marked but stay selectable (redefinition replaces, with
/// snackbar undo). Without a [proposal] (all names are in use) no
/// letter is highlighted and a line says that picking one replaces it.
/// `null` = canceled.
Future<String?> showVariableNamePicker(
  BuildContext context, {
  required String? proposal,
  required Set<String> used,
}) => showGeneralDialog<String>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: const Color(0x8A000000),
  transitionDuration: VxMotion.fast,
  pageBuilder: (context, _, _) => _NamePicker(proposal: proposal, used: used),
  transitionBuilder: (context, animation, _, child) =>
      FadeTransition(opacity: animation, child: child),
);

/// Name picker: 22 letters; a tap saves immediately.
///
/// Centered card inside the safe area. The letters wrap to the width,
/// so a phone in landscape gets three wide rows instead of a clipped
/// grid; if the height is still too small, the card scrolls.
class _NamePicker extends StatelessWidget {
  const _NamePicker({required this.proposal, required this.used});

  /// Edge length of a letter cell (minimum tap target).
  static const double cell = 44;

  /// Widest card: ten letters per row.
  static const double maxWidth = 10 * cell + 9 * VxTokens.space4 + 32;

  /// Suggested free name (`null`: all names are in use).
  final String? proposal;
  final Set<String> used;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final names = allowedDefinitionNames;
    // Custom route without a Scaffold: Material provides the text style.
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        minimum: const EdgeInsets.all(VxTokens.space16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: Container(
              key: const ValueKey('namePicker'),
              decoration: BoxDecoration(
                color: colors.surface1,
                borderRadius: BorderRadius.circular(VxTokens.radiusKey),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(VxTokens.space16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      namesRoute: true,
                      header: true,
                      child: Text(
                        l10n.storeAsVariable,
                        style: VxType.title.copyWith(color: colors.text1),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (proposal == null) ...[
                      const SizedBox(height: VxTokens.space8),
                      Text(
                        l10n.storeAsAllInUse,
                        key: const ValueKey('namePicker:allInUse'),
                        style: VxType.label.copyWith(color: colors.text2),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: VxTokens.space12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: VxTokens.space4,
                      runSpacing: VxTokens.space4,
                      children: [
                        for (final name in names)
                          _LetterCell(
                            name: name,
                            used: used.contains(name),
                            selected: name == proposal,
                            onTap: () => Navigator.of(context).pop(name),
                          ),
                      ],
                    ),
                    const SizedBox(height: VxTokens.space12),
                    _PickerButton(
                      label: l10n.actionCancel,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Letter cell (44 dp): inverted when suggested, outlined with a dot
/// when the name is in use.
class _LetterCell extends StatelessWidget {
  const _LetterCell({
    required this.name,
    required this.used,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool used;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return Semantics(
      button: true,
      label: name,
      value: used ? l10n.storeAsInUse : null,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: ValueKey('nameCell:$name'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: _NamePicker.cell,
          height: _NamePicker.cell,
          decoration: BoxDecoration(
            color: selected ? colors.commit : colors.surface2,
            borderRadius: BorderRadius.circular(VxTokens.radiusChip),
            border: used && !selected
                ? Border.all(color: colors.text2, width: 1.5)
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                name,
                style: VxType.body.copyWith(
                  color: selected ? colors.onCommit : colors.text1,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (used)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    key: ValueKey('nameUsed:$name'),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: selected ? colors.onCommit : colors.text2,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picker button (cancel).
class _PickerButton extends StatelessWidget {
  const _PickerButton({required this.label, required this.onTap});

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
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surface2,
            borderRadius: BorderRadius.circular(VxTokens.radiusChip),
          ),
          child: Text(
            label,
            style: VxType.label.copyWith(color: colors.text1),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
