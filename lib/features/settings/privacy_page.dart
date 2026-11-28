import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../l10n/src/app_localizations.dart';
import 'settings_widgets.dart';

/// Contact on the privacy page.
const String kVertexContactEmail = 'dev.saulich@protonmail.com';

/// this way it stays readable offline.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final body = VxType.body.copyWith(color: colors.text2);
    // Each platform only names its own store and backup service:
    // Apple rejects apps that mention other platforms (guideline 2.3.10).
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => 'apple',
      _ => 'google',
    };

    Widget section(String title, String text) => Padding(
      padding: const EdgeInsets.only(top: VxTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: VxType.label.copyWith(color: colors.text1),
            ),
          ),
          const SizedBox(height: VxTokens.space8),
          Text(text, style: body),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsPageHeader(title: l10n.aboutPrivacy, onBack: onBack),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              VxTokens.space24,
              VxTokens.space8,
              VxTokens.space24,
              VxTokens.space24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Text(l10n.privacySummary, style: body),
              section(l10n.privacyLocalTitle, l10n.privacyLocalBody(platform)),
              section(
                l10n.privacyStoresTitle(platform),
                l10n.privacyStoresBody(platform),
              ),
              section(l10n.privacyContactTitle, l10n.privacyContactBody),
              // Copy instead of select: selectable text would bring almost
              // 1 MB of text editing code into an app that otherwise needs none.
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    VxHaptics.play(VxHaptic.light);
                    Clipboard.setData(
                      const ClipboardData(text: kVertexContactEmail),
                    );
                    VxSnackbar.show(context, text: l10n.privacyEmailCopied);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: VxTokens.space12,
                    ),
                    child: Text(
                      kVertexContactEmail,
                      style: VxType.body.copyWith(color: colors.signal),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: VxTokens.space12),
              Text(
                l10n.privacyUpdated,
                style: VxType.caption.copyWith(color: colors.text2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
