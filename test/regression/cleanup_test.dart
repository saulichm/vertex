import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  test('number views are not notified about unrelated settings', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    var notifications = 0;
    container.listen(numberSettingsProvider, (_, _) => notifications++);
    final settings = container.read(settingsProvider.notifier);
    settings.setLastViewport(GraphViewport.standard(400));
    settings.setTheme(ThemePreference.dark);
    settings.toggleAngleMode();
    // Reading flushes pending updates.
    container.read(numberSettingsProvider);
    expect(notifications, 0);
    settings.setFormatMode(NumberFormatMode.fix);
    expect(
      container.read(numberSettingsProvider).formatMode,
      NumberFormatMode.fix,
    );
    expect(notifications, 1);
  });

  test('every ARB message has a description and is used', () {
    final arb = jsonDecode(
      File('lib/l10n/app_en.arb').readAsStringSync(),
    ) as Map<String, Object?>;
    final source = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.contains('lib/l10n/'))
          file.readAsStringSync(),
    ].join('\n');
    for (final key in arb.keys.where((k) => !k.startsWith('@'))) {
      final meta = arb['@$key'];
      if (key != '@@locale') {
        expect(
          meta is Map && (meta['description'] as String?)?.isNotEmpty == true,
          isTrue,
          reason: '$key has no description',
        );
      }
      expect(
        RegExp('\\.\\s*$key\\b').hasMatch(source),
        isTrue,
        reason: '$key is not used',
      );
    }
  });
}
