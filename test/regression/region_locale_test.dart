import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/region.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Device languages without `intl` date data must not break the
/// variable list (it shows the time of the last change).
void main() {
  for (final locale in const [
    Locale('de', 'DE'),
    Locale('mt', 'MT'),
    Locale('lb', 'LU'),
    Locale('ha', 'NG'),
    Locale('yo', 'NG'),
  ]) {
    testWidgets('variable list with device locale $locale', (tester) async {
      tester.platformDispatcher.localeTestValue = locale;
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(const ProviderScope(child: VertexApp()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('5')]),
            RationalValue.fromInt(5),
            now: DateTime.utc(2026, 5, 1, 10, 30),
          );
      await tester.tap(find.text('ƒ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Variables'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Updated'), findsOneWidget);
    });
  }

  separatorTests();

  test('a missing locale falls back to en', () {
    expect(dateLocaleTag(null), 'en');
  });
}

// Decimal separator "System" (concept 10.14): by region, not only German.
void separatorTests() {
  test('the system separator follows the region', () {
    const settings = Settings();
    String of(Locale? locale) => resolveSeparator(settings, locale);
    for (final comma in const [
      Locale('de', 'DE'),
      Locale('fr', 'FR'),
      Locale('es', 'ES'),
      Locale('it', 'IT'),
      Locale('nl', 'NL'),
      Locale('pl', 'PL'),
      Locale('ru', 'RU'),
      Locale('pt', 'BR'),
      Locale('tr'),
    ]) {
      expect(of(comma), ',', reason: '$comma');
    }
    for (final point in const [
      Locale('en', 'US'),
      Locale('en', 'GB'),
      Locale('de', 'CH'),
      Locale('ja', 'JP'),
      Locale('zh', 'CN'),
      Locale('es', 'MX'),
      // Unknown to intl: fallback.
      Locale('xx', 'YY'),
    ]) {
      expect(of(point), '.', reason: '$point');
    }
    expect(of(null), '.');
  });

  test('an explicit separator wins over the region', () {
    expect(
      resolveSeparator(
        const Settings(separator: DecimalSeparatorPref.point),
        const Locale('fr', 'FR'),
      ),
      '.',
    );
  });
}
