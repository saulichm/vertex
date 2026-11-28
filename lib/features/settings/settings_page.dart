import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/motion.dart';
import '../../design/text_scale.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_dialog.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_sheet.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/deck_page.dart';
import '../../state/editor_events.dart';
import '../../state/editor_notifier.dart';
import '../../state/graph.dart';
import '../../state/history.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';
import 'about_page.dart';
import 'licenses_page.dart';
import 'privacy_page.dart';
import 'settings_widgets.dart';

/// Opens the settings as a full-screen sheet (concept 4.1, 5.5).
Future<void> showSettings(BuildContext context) => VxSheet.show(
  context: context,
  detent: 1.0,
  builder: (context) => const SettingsPage(),
);

/// Settings: a list without subpages except "About" (concept 5.5).
final class SettingsPage extends ConsumerStatefulWidget {
  /// Creates the settings.
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

final class _SettingsPageState extends ConsumerState<SettingsPage> {
  _SettingsRoute _route = _SettingsRoute.list;

  @override
  Widget build(BuildContext context) {
    // Android back goes up one level (subpage → About → list); only in
    // the list does it close the settings.
    return PopScope(
      canPop: _route == _SettingsRoute.list,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(
          () => _route = _route == _SettingsRoute.about
              ? _SettingsRoute.list
              : _SettingsRoute.about,
        );
      },
      // Text only: follows the system text size beyond the app limit.
      child: VxScalableText(child: _page()),
    );
  }

  Widget _page() {
    return switch (_route) {
      _SettingsRoute.list => _SettingsList(
        onAbout: () => setState(() => _route = _SettingsRoute.about),
      ),
      _SettingsRoute.about => AboutPage(
        onBack: () => setState(() => _route = _SettingsRoute.list),
        onPrivacy: () => setState(() => _route = _SettingsRoute.privacy),
        onLicenses: () => setState(() => _route = _SettingsRoute.licenses),
      ),
      _SettingsRoute.privacy => PrivacyPage(
        onBack: () => setState(() => _route = _SettingsRoute.about),
      ),
      _SettingsRoute.licenses => LicensesPage(
        onBack: () => setState(() => _route = _SettingsRoute.about),
      ),
    };
  }
}

enum _SettingsRoute { list, about, privacy, licenses }

/// Settings list (concept 5.5).
class _SettingsList extends ConsumerWidget {
  const _SettingsList({required this.onAbout});

  final VoidCallback onAbout;

  /// Clears the history with snackbar undo.
  void _clearHistory(BuildContext context, WidgetRef ref) {
    final removed = ref.read(historyProvider.notifier).clear();
    if (removed.isEmpty) return;
    // The calculation in the display belongs to a removed entry: left
    // there, its result could no longer be toggled or stored.
    final current = ref.read(currentCalcProvider);
    if (current != null) ref.read(currentCalcProvider.notifier).clear();
    VxHaptics.play(VxHaptic.light);
    final l10n = AppLocalizations.of(context);
    // The snackbar outlives this page: undo must not use its `ref`.
    final container = ProviderScope.containerOf(context, listen: false);
    VxSnackbar.show(
      context,
      text: l10n.snackHistoryCleared,
      actionLabel: l10n.actionUndo,
      onAction: () {
        VxHaptics.play(VxHaptic.light);
        container.read(historyProvider.notifier).restoreEntries(removed);
        if (current != null &&
            container.read(currentCalcProvider) == null &&
            container.read(calculatorEditorProvider).root.isEmpty) {
          container.read(currentCalcProvider.notifier).show(current);
        }
      },
    );
  }

  /// Resets all data (the only confirmation in the app).
  Future<void> _resetAll(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await VxDialog.confirm(
      context: context,
      title: l10n.resetTitle,
      message: l10n.resetMessage,
      cancelLabel: l10n.actionCancel,
      confirmLabel: l10n.actionReset,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    ref.read(graphViewportProvider.notifier).reset();
    ref.read(settingsProvider.notifier).reset();
    ref.read(workspaceProvider.notifier).clear();
    ref.read(historyProvider.notifier).reset();
    // New notifiers: input, undo/redo stacks, the displayed calculation
    // and pending messages are data as well.
    ref
      ..invalidate(calculatorEditorProvider)
      ..invalidate(detailEditorProvider)
      ..invalidate(graphEditorProvider)
      ..invalidate(currentCalcProvider)
      ..invalidate(deckPageProvider)
      ..invalidate(commitErrorProvider)
      ..invalidate(lastCommitProvider);
    VxHaptics.play(VxHaptic.light);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final settingsNot = ref.read(settingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsPageHeader(
          title: l10n.settingsTitle,
          onClose: () => Navigator.of(context).pop(),
        ),
        Expanded(
          child: ListView(
            // "About" replaces the list: coming back, it is where it was.
            key: const PageStorageKey<String>('settingsList'),
            padding: const EdgeInsets.fromLTRB(
              VxTokens.space16,
              VxTokens.space8,
              VxTokens.space16,
              VxTokens.space24,
            ),
            children: [
              _Group(
                title: l10n.settingsAppearance,
                child: SettingsOptions<ThemePreference>(
                  value: settings.theme,
                  onChanged: settingsNot.setTheme,
                  options: [
                    (ThemePreference.system, l10n.themeSystem),
                    (ThemePreference.light, l10n.themeLight),
                    (ThemePreference.dark, l10n.themeDark),
                  ],
                ),
              ),
              _Group(
                title: l10n.settingsNumbers,
                child: Column(
                  children: [
                    SettingsOptions<NumberFormatMode>(
                      label: l10n.settingsFormat,
                      value: settings.formatMode,
                      onChanged: settingsNot.setFormatMode,
                      options: [
                        (NumberFormatMode.auto, l10n.formatAuto),
                        (NumberFormatMode.fix, l10n.formatFix),
                        (NumberFormatMode.sci, l10n.formatSci),
                        (NumberFormatMode.eng, l10n.formatEng),
                      ],
                    ),
                    if (settings.formatMode != NumberFormatMode.auto &&
                        settings.displayBase != 10)
                      _Hint(
                        key: const ValueKey('hint:base'),
                        text: l10n.settingsBaseHint,
                      ),
                    // Auto shows up to 12 digits on its own: the number
                    // of digits only applies to Fix, Sci and Eng.
                    _StepperRow(
                      label: switch (settings.formatMode) {
                        NumberFormatMode.auto => l10n.settingsDigits,
                        NumberFormatMode.fix => l10n.settingsDigitsFix,
                        NumberFormatMode.sci ||
                        NumberFormatMode.eng => l10n.settingsDigitsSci,
                      },
                      value: settings.formatDigits,
                      min: 0,
                      max: 12,
                      onChanged: settingsNot.setFormatDigits,
                      enabled: settings.formatMode != NumberFormatMode.auto,
                      hint: settings.formatMode == NumberFormatMode.auto
                          ? l10n.settingsDigitsHint
                          : null,
                    ),
                    const _Divider(),
                    SettingsOptions<DecimalSeparatorPref>(
                      label: l10n.settingsSeparator,
                      value: settings.separator,
                      onChanged: settingsNot.setSeparator,
                      options: [
                        (DecimalSeparatorPref.system, l10n.sepSystem),
                        (DecimalSeparatorPref.comma, l10n.sepComma),
                        (DecimalSeparatorPref.point, l10n.sepPoint),
                      ],
                    ),
                    const _Divider(),
                    _ToggleRow(
                      label: l10n.settingsGrouping,
                      value: settings.digitGrouping,
                      onChanged: settingsNot.setDigitGrouping,
                    ),
                    // Fractions as the standard form only exist in Auto.
                    _ToggleRow(
                      label: l10n.settingsFractions,
                      value: settings.preferFractions,
                      onChanged: settingsNot.setPreferFractions,
                      enabled: settings.formatMode == NumberFormatMode.auto,
                      hint: settings.formatMode == NumberFormatMode.auto
                          ? null
                          : l10n.settingsFractionsHint,
                    ),
                  ],
                ),
              ),
              _Group(
                title: l10n.settingsCalc,
                child: SettingsOptions<AngleStartPref>(
                  label: l10n.settingsAngleStart,
                  value: settings.angleStart,
                  onChanged: settingsNot.setAngleStart,
                  options: [
                    (AngleStartPref.last, l10n.angleLast),
                    (AngleStartPref.deg, l10n.angleDeg),
                    (AngleStartPref.rad, l10n.angleRad),
                  ],
                ),
              ),
              _Group(
                title: l10n.settingsInteraction,
                child: _ToggleRow(
                  label: l10n.settingsHaptics,
                  value: settings.haptics,
                  onChanged: settingsNot.setHaptics,
                ),
              ),
              _Group(
                title: l10n.settingsData,
                child: Column(
                  children: [
                    SettingsActionRow(
                      label: l10n.settingsClearHistory,
                      onTap: () => _clearHistory(context, ref),
                    ),
                    SettingsActionRow(
                      label: l10n.settingsResetAll,
                      destructive: true,
                      onTap: () => _resetAll(context, ref),
                    ),
                  ],
                ),
              ),
              _Group(
                title: l10n.settingsInfo,
                child: SettingsActionRow(
                  label: l10n.settingsAbout,
                  chevron: true,
                  onTap: onAbout,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Group: title + card.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: VxTokens.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: VxTokens.space12,
              bottom: VxTokens.space8,
            ),
            child: Text(
              title.toUpperCase(),
              style: VxType.caption.copyWith(color: colors.text2),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: colors.surface1,
              borderRadius: BorderRadius.circular(VxTokens.radiusKey),
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Divider between sections of a group.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: VxColors.of(context).hairline);
}

/// Hint line inside a group (why a setting has no effect right now).
class _Hint extends StatelessWidget {
  const _Hint({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VxTokens.space16,
        VxTokens.space4,
        VxTokens.space16,
        VxTokens.space8,
      ),
      child: Text(
        text,
        style: VxType.caption.copyWith(color: VxColors.of(context).text2),
      ),
    );
  }
}

/// Row label; disabled rows are greyed out and explain themselves in a
/// second line.
class _LabelWithHint extends StatelessWidget {
  const _LabelWithHint({
    required this.label,
    required this.hint,
    required this.enabled,
  });

  final String label;
  final String? hint;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: VxType.body.copyWith(
            color: enabled ? colors.text1 : colors.text3,
          ),
        ),
        if (hint case final hint?)
          Text(hint, style: VxType.caption.copyWith(color: colors.text2)),
      ],
    );
  }
}

/// Toggle row (custom switch, no Material look).
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.hint,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// `false`: greyed out and without effect (the value is kept).
  final bool enabled;

  /// One line below the label that says why the row is disabled.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      hint: hint,
      excludeSemantics: true,
      onTap: enabled ? () => onChanged(!value) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                VxHaptics.play(VxHaptic.selection);
                onChanged(!value);
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VxTokens.space16,
            vertical: VxTokens.space12,
          ),
          child: Row(
            children: [
              Expanded(
                child: _LabelWithHint(
                  label: label,
                  hint: hint,
                  enabled: enabled,
                ),
              ),
              Opacity(
                opacity: enabled ? 1 : 0.4,
                child: _VxSwitch(value: value),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Switch (48 × 28, the knob slides, on = signal color).
///
/// Off, the track is outlined and the knob is drawn in `text2`: track
/// and knob alone differ from the card by less than 1.5:1.
class _VxSwitch extends StatelessWidget {
  const _VxSwitch({required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return AnimatedContainer(
      duration: VxMotion.reducedMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      width: 48,
      height: 28,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: value ? colors.signal : colors.surface3,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value ? colors.signal : colors.text2,
          width: 1.5,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
      ),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: value ? colors.bg : colors.text2,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Stepper row (digits 0…12, no slider per concept 16.3).
class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.enabled = true,
    this.hint,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  /// `false`: greyed out and without effect (the value is kept).
  final bool enabled;

  /// One line below the label that says why the row is disabled.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    // One adjustable node: label, value and increase/decrease actions
    // (the two icon buttons are painted and have no text).
    return Semantics(
      container: true,
      label: label,
      value: '$value',
      hint: hint,
      enabled: enabled,
      increasedValue: enabled && value < max ? '${value + 1}' : null,
      decreasedValue: enabled && value > min ? '${value - 1}' : null,
      onIncrease: enabled && value < max ? () => onChanged(value + 1) : null,
      onDecrease: enabled && value > min ? () => onChanged(value - 1) : null,
      excludeSemantics: true,
      child: _row(context, colors),
    );
  }

  Widget _row(BuildContext context, VxColors colors) {
    // The step buttons bring 4 dp of tap area on every side.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VxTokens.space16,
        VxTokens.space8,
        VxTokens.space12,
        VxTokens.space8,
      ),
      child: Row(
        children: [
          Expanded(
            child: _LabelWithHint(label: label, hint: hint, enabled: enabled),
          ),
          _StepButton(
            icon: VxIconKind.minus,
            enabled: enabled && value > min,
            onTap: () => onChanged(value - 1),
          ),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(24),
            child: Text(
              '$value',
              maxLines: 1,
              softWrap: false,
              style: VxType.body.copyWith(
                color: enabled ? colors.text1 : colors.text3,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          _StepButton(
            icon: VxIconKind.plus,
            enabled: enabled && value < max,
            onTap: () => onChanged(value + 1),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final VxIconKind icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled
          ? () {
              VxHaptics.play(VxHaptic.selection);
              onTap();
            }
          : null,
      // Tap area 44 dp around the 36 dp button.
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(VxTokens.radiusChip),
            ),
            child: Center(
              child: VxIcon(icon, color: enabled ? colors.text1 : colors.text3),
            ),
          ),
        ),
      ),
    );
  }
}
