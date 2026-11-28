import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/text_scale.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/settings.dart';
import 'settings_widgets.dart';

/// First launch: the appearance is chosen before the app opens
/// (concept 5.5).
///
/// Nothing is selected at first. A tap on an option applies it at once,
/// so the page itself shows what it looks like; "Continue" confirms and
/// is only available once an option is selected.
class AppearanceChoice extends ConsumerStatefulWidget {
  const AppearanceChoice({super.key});

  @override
  ConsumerState<AppearanceChoice> createState() => _AppearanceChoiceState();
}

class _AppearanceChoiceState extends ConsumerState<AppearanceChoice> {
  ThemePreference? _selected;

  void _select(ThemePreference theme) {
    setState(() => _selected = theme);
    ref.read(settingsProvider.notifier).setTheme(theme);
  }

  void _confirm() {
    VxHaptics.play(VxHaptic.light);
    ref.read(settingsProvider.notifier).confirmAppearance();
  }

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            // Text only: follows the system text size beyond the app
            // limit. Scrolls if the height is too small.
            child: VxScalableText(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(VxTokens.space24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.settingsAppearance,
                        style: VxType.title.copyWith(color: colors.text1),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: VxTokens.space8),
                    Text(
                      l10n.appearanceChoiceMessage,
                      style: VxType.body.copyWith(color: colors.text2),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: VxTokens.space24),
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surface1,
                        borderRadius: BorderRadius.circular(VxTokens.radiusKey),
                      ),
                      child: SettingsOptions<ThemePreference>(
                        value: _selected,
                        onChanged: _select,
                        options: [
                          (ThemePreference.system, l10n.themeSystemDefault),
                          (ThemePreference.light, l10n.themeLight),
                          (ThemePreference.dark, l10n.themeDark),
                        ],
                      ),
                    ),
                    const SizedBox(height: VxTokens.space24),
                    _ContinueButton(
                      label: l10n.actionContinue,
                      onTap: _selected == null ? null : _confirm,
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

/// "Continue" (inverted like the `=` key; muted while [onTap] is
/// `null`).
class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        key: const ValueKey('appearance:continue'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: VxTokens.space12),
          decoration: BoxDecoration(
            color: enabled ? colors.commit : colors.surface2,
            borderRadius: BorderRadius.circular(VxTokens.radiusKey),
          ),
          child: Text(
            label,
            style: VxType.label.copyWith(
              color: enabled ? colors.onCommit : colors.text3,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
