import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../l10n/src/app_localizations.dart';
import 'settings_widgets.dart';

/// License list (custom presentation, no Material look).
class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  /// Started once; a rebuild does not collect the licenses again.
  late final Future<List<LicenseEntry>> _entries = _licenses();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsPageHeader(title: l10n.aboutLicenses, onBack: widget.onBack),
        Expanded(
          child: FutureBuilder<List<LicenseEntry>>(
            future: _entries,
            builder: (context, snapshot) {
              final entries = snapshot.data ?? const <LicenseEntry>[];
              return ListView.builder(
                padding: const EdgeInsets.all(VxTokens.space16),
                itemCount: entries.length,
                itemBuilder: (context, index) =>
                    _LicenseCard(entry: entries[index]),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Collects all licenses (packages + Flutter).
  Future<List<LicenseEntry>> _licenses() async {
    final entries = <LicenseEntry>[];
    await for (final license in LicenseRegistry.licenses) {
      final paragraphs = license.paragraphs.map((p) => p.text).toList();
      entries.add(
        LicenseEntry(
          packages: license.packages.toList()..sort(),
          text: paragraphs.join('\n'),
        ),
      );
    }
    entries.sort((a, b) => a.packages.join().compareTo(b.packages.join()));
    return entries;
  }
}

/// License entry (packages + text).
@immutable
final class LicenseEntry {
  /// Creates the entry.
  const LicenseEntry({required this.packages, required this.text});

  /// Packages.
  final List<String> packages;

  /// License text.
  final String text;
}

/// License card (package names + text).
class _LicenseCard extends StatelessWidget {
  const _LicenseCard({required this.entry});

  final LicenseEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: VxTokens.space12),
      padding: const EdgeInsets.all(VxTokens.space16),
      decoration: BoxDecoration(
        color: colors.surface1,
        borderRadius: BorderRadius.circular(VxTokens.radiusKey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.packages.join(', '),
            style: VxType.label.copyWith(color: colors.text1),
          ),
          const SizedBox(height: VxTokens.space8),
          Text(entry.text, style: VxType.caption.copyWith(color: colors.text2)),
        ],
      ),
    );
  }
}
