import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../l10n/src/app_localizations.dart';

/// Page header: title + close.
class SettingsPageHeader extends StatelessWidget {
  const SettingsPageHeader({
    super.key,
    required this.title,
    this.onBack,
    this.onClose,
  });

  final String title;
  final VoidCallback? onBack;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: VxTokens.topBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: VxTokens.space16,
          right: VxTokens.space8,
        ),
        child: Row(
          children: [
            if (onBack != null)
              _HeadButton(
                icon: VxIconKind.caretLeft,
                label: l10n.libraryBack,
                onTap: onBack!,
              ),
            Expanded(
              // Names the route: announced when the page opens.
              child: Semantics(
                namesRoute: true,
                header: true,
                child: Text(
                  title,
                  style: VxType.title.copyWith(color: colors.text1),
                ),
              ),
            ),
            if (onClose != null)
              _HeadButton(
                icon: VxIconKind.x,
                label: l10n.libraryClose,
                onTap: onClose!,
              ),
          ],
        ),
      ),
    );
  }
}

class _HeadButton extends StatelessWidget {
  const _HeadButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final VxIconKind icon;

  /// Spoken name (the icon is painted, without text).
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          VxHaptics.play(VxHaptic.light);
          onTap();
        },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(child: VxIcon(icon, color: VxColors.of(context).text2)),
        ),
      ),
    );
  }
}

/// Action row (clear, reset, About).
class SettingsActionRow extends StatelessWidget {
  const SettingsActionRow({
    super.key,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.chevron = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          VxHaptics.play(VxHaptic.light);
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VxTokens.space16,
            vertical: VxTokens.space12,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: VxType.body.copyWith(
                    color: destructive ? colors.error : colors.text1,
                  ),
                ),
              ),
              if (chevron) VxIcon(VxIconKind.caretRight, color: colors.text3),
            ],
          ),
        ),
      ),
    );
  }
}

/// Option rows with a check mark (single choice).
///
/// [label] titles the choice as a small line when a group contains
/// several choices (otherwise e.g. "System" would appear twice without
/// context).
class SettingsOptions<T extends Object> extends StatelessWidget {
  const SettingsOptions({
    super.key,
    required this.value,
    required this.onChanged,
    required this.options,
    this.label,
  });

  /// Selected option (`null`: none yet).
  final T? value;
  final ValueChanged<T> onChanged;
  final List<(T, String)> options;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label case final label?)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              VxTokens.space16,
              VxTokens.space12,
              VxTokens.space16,
              VxTokens.space4,
            ),
            child: Semantics(
              header: true,
              child: Text(
                label,
                style: VxType.caption.copyWith(color: colors.text2),
              ),
            ),
          ),
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              thickness: 1,
              color: colors.hairline,
              indent: 16,
            ),
          Semantics(
            button: true,
            selected: options[i].$1 == value,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                VxHaptics.play(VxHaptic.selection);
                onChanged(options[i].$1);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: VxTokens.space16,
                  vertical: VxTokens.space12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        options[i].$2,
                        style: VxType.body.copyWith(color: colors.text1),
                      ),
                    ),
                    if (options[i].$1 == value)
                      VxIcon(VxIconKind.check, color: colors.signal),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
