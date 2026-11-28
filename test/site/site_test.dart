import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/settings/privacy_page.dart';
import 'package:vertex/l10n/src/app_localizations.dart';

/// The public privacy page (`site/privacy.html`) must say the same as
/// the page in the app. It names both backup services and stores, the
/// app only those of its own platform.
void main() {
  final page = File('site/privacy.html').readAsStringSync();

  // Lead-in before the service, and the website wording with both.
  const backups = {'en': ('through', 'Google or iCloud')};

  for (final code in ['en']) {
    test('privacy page matches the app ($code)', () async {
      final l10n = await AppLocalizations.delegate.load(Locale(code));
      expect(page, contains(l10n.privacySummary));
      expect(page, contains(l10n.privacyLocalTitle));
      expect(page, contains(l10n.privacyContactBody));
      expect(page, contains(l10n.privacyUpdated));
      final (lead, both) = backups[code]!;
      for (final (platform, service) in [
        ('apple', 'iCloud'),
        ('google', 'Google'),
      ]) {
        final inApp = l10n.privacyLocalBody(platform);
        expect(inApp, contains('$lead $service'));
        expect(
          page,
          contains(inApp.replaceFirst('$lead $service', '$lead $both')),
        );
      }
    });
  }

  test('pages name the contact address of the app', () {
    for (final name in ['privacy.html', 'support.html']) {
      expect(
        File('site/$name').readAsStringSync(),
        contains('mailto:$kVertexContactEmail'),
        reason: name,
      );
    }
  });

  // The privacy page promises: no third-party content.
  test('pages load nothing from other servers', () {
    final remote = RegExp(
      r'''src=["']https?:|<link[^>]+href=["']https?:|url\(\s*["']?https?:|@import''',
    );
    final files = Directory('site').listSync().whereType<File>().where(
      (file) => file.path.endsWith('.html') || file.path.endsWith('.css'),
    );
    expect(files, isNotEmpty);
    for (final file in files) {
      expect(
        remote.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });

  test('local links and anchors lead somewhere', () {
    final pages = Directory('site')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.html'));
    for (final page in pages) {
      final html = page.readAsStringSync();
      for (final match in RegExp(r'href="([^"]+)"').allMatches(html)) {
        final href = match.group(1)!;
        if (href.startsWith('http') || href.startsWith('mailto:')) continue;
        final parts = href.split('#');
        final target = parts.first == './' || parts.first.isEmpty
            ? (parts.first.isEmpty ? page : File('site/index.html'))
            : File('site/${parts.first}');
        expect(target.existsSync(), isTrue, reason: '${page.path}: $href');
        if (parts.length > 1) {
          expect(
            target.readAsStringSync(),
            contains('id="${parts[1]}"'),
            reason: '${page.path}: $href',
          );
        }
      }
    }
  });

  test('privacy and support link to each other', () {
    expect(
      File('site/privacy.html').readAsStringSync(),
      contains('href="support.html"'),
    );
    expect(
      File('site/support.html').readAsStringSync(),
      contains('href="privacy.html"'),
    );
  });

  test('the style sheet has no rules for elements the pages do not use', () {
    final html = [
      for (final name in ['index', 'privacy', 'support'])
        File('site/$name.html').readAsStringSync(),
    ].join();
    final css = File('site/style.css').readAsStringSync();
    for (final match in RegExp(
      r'^([a-z][a-z0-9]*)[ .{]',
      multiLine: true,
    ).allMatches(css)) {
      final element = match.group(1)!;
      expect(html, contains('<$element'), reason: element);
    }
  });
}
