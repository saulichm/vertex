import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../l10n/src/app_localizations.dart';
import 'settings_widgets.dart';

/// App version from `pubspec.yaml`; Flutter inserts it at build time. No
/// package is needed for that (concept 16.3).
const String kVertexVersion = String.fromEnvironment('FLUTTER_BUILD_NAME');

/// About page: title, version, privacy, licenses.
class AboutPage extends StatelessWidget {
  const AboutPage({
    super.key,
    required this.onBack,
    required this.onPrivacy,
    required this.onLicenses,
  });

  final VoidCallback onBack;
  final VoidCallback onPrivacy;
  final VoidCallback onLicenses;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsPageHeader(title: l10n.settingsAbout, onBack: onBack),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(VxTokens.space24),
            children: [
              Text(
                l10n.appTitle,
                style: VxType.title.copyWith(color: colors.text1),
              ),
              const SizedBox(height: VxTokens.space4),
              Text(
                l10n.aboutVersion(kVertexVersion),
                style: VxType.body.copyWith(color: colors.text2),
              ),
              const SizedBox(height: VxTokens.space24),
              SettingsActionRow(
                label: l10n.aboutPrivacy,
                chevron: true,
                onTap: onPrivacy,
              ),
              SettingsActionRow(
                label: l10n.aboutLicenses,
                chevron: true,
                onTap: onLicenses,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Privacy page as local text: the app must not access the internet, and
