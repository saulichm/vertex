import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

/// Settings that have no effect in the current format are greyed out
/// and say why.
void main() {
  Finder inSettings(FinderBase<Element> matching) =>
      find.descendant(of: find.byType(SettingsPage), matching: matching);

  Future<ProviderContainer> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('topBar:settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return ProviderScope.containerOf(tester.element(find.byType(SettingsPage)));
  }

  testWidgets('Auto: digits disabled with a hint, fractions enabled', (
    tester,
  ) async {
    final container = await open(tester);
    expect(inSettings(find.text('Applies to Fix, Sci and Eng')), findsOne);
    await tester.tap(inSettings(find.byKey(const ValueKey('icon:plus'))));
    await tester.pump();
    expect(container.read(settingsProvider).formatDigits, 6);
    expect(inSettings(find.text('Applies to the format Auto')), findsNothing);
    await tester.tap(inSettings(find.text('Prefer fractions')));
    await tester.pump();
    expect(container.read(settingsProvider).preferFractions, isTrue);
  });

  testWidgets('Fix: digits enabled and named, fractions disabled', (
    tester,
  ) async {
    final container = await open(tester);
    container
        .read(settingsProvider.notifier)
        .setFormatMode(NumberFormatMode.fix);
    await tester.pump();
    expect(inSettings(find.text('Decimal places')), findsOne);
    expect(inSettings(find.text('Applies to Fix, Sci and Eng')), findsNothing);
    await tester.tap(inSettings(find.byKey(const ValueKey('icon:plus'))));
    await tester.pump();
    expect(container.read(settingsProvider).formatDigits, 7);
    expect(inSettings(find.text('Applies to the format Auto')), findsOne);
    await tester.tap(inSettings(find.text('Prefer fractions')));
    await tester.pump();
    expect(container.read(settingsProvider).preferFractions, isFalse);

    container
        .read(settingsProvider.notifier)
        .setFormatMode(NumberFormatMode.sci);
    await tester.pump();
    expect(inSettings(find.text('Significant digits')), findsOne);
  });

  testWidgets('a number system with Fix shows the hint', (tester) async {
    final container = await open(tester);
    expect(inSettings(find.byKey(const ValueKey('hint:base'))), findsNothing);
    container.read(settingsProvider.notifier)
      ..setDisplayBase(16)
      ..setFormatMode(NumberFormatMode.fix);
    await tester.pump();
    expect(inSettings(find.byKey(const ValueKey('hint:base'))), findsOne);
    container
        .read(settingsProvider.notifier)
        .setFormatMode(NumberFormatMode.auto);
    await tester.pump();
    expect(inSettings(find.byKey(const ValueKey('hint:base'))), findsNothing);
  });
}
