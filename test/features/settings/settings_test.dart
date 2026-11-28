import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/settings/about_page.dart';
import 'package:vertex/features/settings/privacy_page.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/deck_page.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('topBar:settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder inSettings(FinderBase<Element> matching) =>
      find.descendant(of: find.byType(SettingsPage), matching: matching);

  /// Scrolls [target] into view (the list only builds what is visible).
  Future<void> scrollTo(WidgetTester tester, Finder target) async {
    final list = find.descendant(
      of: find.byType(SettingsPage),
      matching: find.byType(ListView),
    );
    for (var i = 0; i < 12 && target.evaluate().isEmpty; i++) {
      await tester.drag(list.first, const Offset(0, -300));
      await tester.pump();
    }
  }

  /// Scrolls [target] into view and taps (fixed pumps, no settle:
  /// the calculator caret keeps blinking behind the sheet).
  Future<void> tapSetting(WidgetTester tester, Finder target) async {
    await scrollTo(tester, target);
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
  }

  group('settings', () {
    testWidgets('directly to the right of ƒ, also in the graph and in HEX', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpApp(tester);
      final container = containerOf(tester);
      container.read(settingsProvider.notifier).setDisplayBase(16);
      await tester.pump();
      final gear = find.byKey(const ValueKey('topBar:settings'));
      expect(
        tester.getRect(gear).left,
        greaterThan(tester.getRect(find.text('ƒ')).right),
      );
      expect(tester.getSize(gear), const Size(44, 44));
      await tester.tap(find.text('Graph'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await openSettings(tester);
      expect(inSettings(find.text('Settings')), findsOneWidget);
      expect(container.read(settingsProvider).displayBase, 16);
    });

    testWidgets('gear opens the settings full screen', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      expect(inSettings(find.text('Settings')), findsOneWidget);
      expect(inSettings(find.text('System')), findsWidgets);
      await scrollTo(tester, inSettings(find.text('About Vertex')));
      expect(inSettings(find.text('About Vertex')), findsOneWidget);
    });

    testWidgets('Android back: About Vertex → list → closed', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('About Vertex')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(inSettings(find.text('Licenses')), findsOneWidget);
      // ignore: invalid_use_of_protected_member
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(inSettings(find.text('Licenses')), findsNothing);
      expect(inSettings(find.text('Settings')), findsOneWidget);
      // ignore: invalid_use_of_protected_member
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SettingsPage), findsNothing);
    });

    testWidgets('the list is where it was after About Vertex', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      double offset() => tester
          .state<ScrollableState>(inSettings(find.byType(Scrollable)).first)
          .position
          .pixels;
      await tapSetting(tester, inSettings(find.text('About Vertex')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(inSettings(find.text('Licenses')), findsOneWidget);
      await tester.tap(
        inSettings(find.byKey(const ValueKey('icon:caretLeft'))),
      );
      await tester.pump();
      expect(inSettings(find.text('About Vertex')), findsOneWidget);
      expect(offset(), greaterThan(100));
    });

    testWidgets('selecting a theme switches it', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      final container = containerOf(tester);
      expect(container.read(settingsProvider).theme, ThemePreference.system);
      await tapSetting(tester, inSettings(find.text('Dark')));
      expect(container.read(settingsProvider).theme, ThemePreference.dark);
      await tapSetting(tester, inSettings(find.text('Light')));
      expect(container.read(settingsProvider).theme, ThemePreference.light);
    });

    testWidgets('format and digits', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      final container = containerOf(tester);
      await tapSetting(tester, inSettings(find.text('Fix')));
      expect(container.read(settingsProvider).formatMode, NumberFormatMode.fix);
      expect(container.read(settingsProvider).formatDigits, 6);
      await tapSetting(
        tester,
        inSettings(find.byKey(const ValueKey('icon:plus'))),
      );
      expect(container.read(settingsProvider).formatDigits, 7);
      await tapSetting(
        tester,
        inSettings(find.byKey(const ValueKey('icon:minus'))),
      );
      expect(container.read(settingsProvider).formatDigits, 6);
    });

    testWidgets('toggles and options', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      final container = containerOf(tester);
      await tapSetting(tester, inSettings(find.text('Point')));
      expect(
        container.read(settingsProvider).separator,
        DecimalSeparatorPref.point,
      );
      await tapSetting(tester, inSettings(find.text('Digit grouping')));
      expect(container.read(settingsProvider).digitGrouping, isFalse);
      await tapSetting(tester, inSettings(find.text('Prefer fractions')));
      expect(container.read(settingsProvider).preferFractions, isTrue);
      await tapSetting(tester, inSettings(find.text('DEG')));
      expect(container.read(settingsProvider).angleStart, AngleStartPref.deg);
      await tapSetting(tester, inSettings(find.text('Haptic feedback')));
      expect(container.read(settingsProvider).haptics, isFalse);
    });

    testWidgets('clear history with undo', (tester) async {
      await pumpApp(tester);
      final container = containerOf(tester);
      container
          .read(historyProvider.notifier)
          .addEntry(
            kind: HistoryKind.calculation,
            input: MathRow(const [CharNode('1')]),
            result: RationalValue.fromInt(1),
            angleMode: AngleMode.deg,
          );
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('Clear history')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(container.read(historyProvider).entries, isEmpty);
      expect(find.text('History cleared'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(container.read(historyProvider).entries, hasLength(1));
    });

    testWidgets('reset confirms everything', (tester) async {
      await pumpApp(tester);
      final container = containerOf(tester);
      container.read(settingsProvider.notifier).setTheme(ThemePreference.dark);
      container
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('1')]),
            RationalValue.fromInt(1),
          );
      container
          .read(graphViewportProvider.notifier)
          .setViewport(GraphViewport.standard(400).copyWith(centerX: 3));
      expect(container.read(graphViewportProvider), isNotNull);
      container.read(deckPageProvider.notifier).show(2);
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('Reset all data')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Reset all data?'), findsOneWidget);
      await tester.tap(find.text('Reset'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // After the reset the graph canvas commits the standard
      // viewport (origin centered), hence only this part.
      final settings = container.read(settingsProvider);
      expect(settings.copyWith(graph: const GraphPrefs()), const Settings());
      expect(container.read(workspaceProvider).variables, isEmpty);
      expect(container.read(deckPageProvider), 0);
      expect(container.read(graphViewportProvider)?.centerX ?? 0, 0);
      // The settings stay open.
      expect(inSettings(find.text('Reset all data')), findsOneWidget);
    });

    testWidgets('canceling the reset changes nothing', (tester) async {
      await pumpApp(tester);
      final container = containerOf(tester);
      container.read(settingsProvider.notifier).setTheme(ThemePreference.dark);
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('Reset all data')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(container.read(settingsProvider).theme, ThemePreference.dark);
    });

    testWidgets('About page with version and licenses', (tester) async {
      LicenseRegistry.addLicense(
        () => Stream.value(
          const LicenseEntryWithLineBreaks(['test-paket'], 'Testlizenz'),
        ),
      );
      await pumpApp(tester);
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('About Vertex')));
      expect(find.text('Version $kVertexVersion'), findsOneWidget);
      await tester.tap(find.text('Licenses'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('test-paket'), findsOneWidget);
    });

    test('the displayed version comes from pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version:\s*([^+\s]+)',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1);
      expect(kVertexVersion, version);
    });

    testWidgets('privacy page: content and Android back', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('About Vertex')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Privacy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining('does not collect personal data'),
        findsOneWidget,
      );
      await scrollTo(tester, find.text(kVertexContactEmail));
      expect(find.text(kVertexContactEmail), findsOneWidget);
      // ignore: invalid_use_of_protected_member
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Licenses'), findsOneWidget);
    });

    // Apple rejects apps that name other platforms (guideline 2.3.10).
    testWidgets(
      'privacy page only names its own platform',
      (tester) async {
        tester.view.physicalSize = const Size(400, 2000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pumpApp(tester);
        await openSettings(tester);
        await tapSetting(tester, inSettings(find.text('About Vertex')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Privacy'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        // The whole page is built, otherwise the test only checks the start.
        expect(inSettings(find.text(kVertexContactEmail)), findsOneWidget);
        final apple = defaultTargetPlatform == TargetPlatform.iOS;
        final own = apple ? ['App Store', 'iCloud'] : ['Google Play', 'Google'];
        final foreign = apple ? ['Google'] : ['App Store', 'iCloud'];
        for (final name in own) {
          expect(inSettings(find.textContaining(name)), findsWidgets);
        }
        for (final name in foreign) {
          expect(inSettings(find.textContaining(name)), findsNothing);
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );

    testWidgets('privacy page copies the contact address', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpApp(tester);
      await openSettings(tester);
      await tapSetting(tester, inSettings(find.text('About Vertex')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Privacy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await scrollTo(tester, find.text(kVertexContactEmail));
      await tester.ensureVisible(find.text(kVertexContactEmail));
      await tester.pump();
      await tester.tap(find.text(kVertexContactEmail));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(copied, kVertexContactEmail);
      expect(find.text('Address copied'), findsOneWidget);
      // Let the snackbar timer run out.
      await tester.pump(const Duration(seconds: 10));
    });
  });
}
