import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/settings/privacy_page.dart';
import 'package:vertex/l10n/src/app_localizations.dart';

/// The public privacy text (`PRIVACY.md`, the address the stores get)
/// must say the same as the page in the app. It names both backup
/// services and stores, the app only those of its own platform.
void main() {
  final privacy = File('PRIVACY.md').readAsStringSync();
  final support = File('SUPPORT.md').readAsStringSync();

  // Lead-in before the service, and the wording with both.
  const backups = {'en': ('through', 'Google or iCloud')};

  for (final code in ['en']) {
    test('the privacy text matches the app ($code)', () async {
      final l10n = await AppLocalizations.delegate.load(Locale(code));
      expect(privacy, contains(l10n.privacySummary));
      expect(privacy, contains(l10n.privacyLocalTitle));
      expect(privacy, contains(l10n.privacyContactBody));
      expect(privacy, contains(l10n.privacyUpdated));
      final (lead, both) = backups[code]!;
      for (final (platform, service) in [
        ('apple', 'iCloud'),
        ('google', 'Google'),
      ]) {
        final inApp = l10n.privacyLocalBody(platform);
        expect(inApp, contains('$lead $service'));
        expect(
          privacy,
          contains(inApp.replaceFirst('$lead $service', '$lead $both')),
        );
      }
    });
  }

  test('both texts name the contact address of the app', () {
    expect(privacy, contains('<$kVertexContactEmail>'));
    expect(support, contains('<$kVertexContactEmail>'));
  });

  test('privacy and support link to each other', () {
    expect(privacy, contains('(SUPPORT.md)'));
    expect(support, contains('(PRIVACY.md)'));
  });

  test('the store texts give the addresses of both files', () {
    final listing = File('docs/store-listing.md').readAsStringSync();
    const base = 'https://github.com/saulichm/vertex/blob/master';
    expect(listing, contains('$base/PRIVACY.md'));
    expect(listing, contains('$base/SUPPORT.md'));
  });
}
