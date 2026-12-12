// Starts the real app on a device or simulator, drives it and stores
// the store screenshots. The run is also the smoke test for iOS:
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/store_screenshots_test.dart -d <device>
//
// The images end up in `build/screenshots/<language>/` (see the driver).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/function_card.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/features/graph/point_card.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  MathRow row(String linear) =>
      (fromLinear(linear) as Ok<MathRow, MathError>).value;

  /// Waits in real time. No settle: the caret blinks permanently.
  Future<void> wait(WidgetTester tester, [int milliseconds = 600]) async {
    final end = DateTime.now().add(Duration(milliseconds: milliseconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final locale in const [Locale('en')]) {
    testWidgets('walkthrough and screenshots (${locale.languageCode})', (
      tester,
    ) async {
      final l10n = await AppLocalizations.delegate.load(locale);
      var androidSurfaceConverted = false;

      Future<void> shot(String name) async {
        // Otherwise Android delivers an empty image.
        if (Platform.isAndroid && !androidSurfaceConverted) {
          await binding.convertFlutterSurfaceToImage();
          androidSurfaceConverted = true;
        }
        await wait(tester, 400);
        await binding.takeScreenshot('${locale.languageCode}/$name');
      }

      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(locale),
          child: VertexApp(locale: locale),
        ),
      );
      await wait(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      final editor = container.read(calculatorEditorProvider.notifier);
      final settings = container.read(settingsProvider.notifier);

      // The store shows the dark theme first. The file names carry the
      // order of the store, not the order of this walkthrough.
      settings.setTheme(ThemePreference.dark);
      await wait(tester);

      /// The current screen once more in the light theme.
      Future<void> lightShot(String name) async {
        settings.setTheme(ThemePreference.light);
        await wait(tester);
        await shot(name);
        settings.setTheme(ThemePreference.dark);
        await wait(tester);
      }

      // The one-time tip about the exponent should not cover an image.
      settings.markTipSeen(TipIds.supExit);

      // Real taps: 12 + 3 = 15.
      for (final id in ['d1', 'd2', 'plus', 'd3', 'equals']) {
        await tester.tap(find.byKey(ValueKey('key:$id')));
        await wait(tester, 150);
      }
      expect(
        container.read(historyProvider).entries.last.result,
        RationalValue.fromInt(15),
      );

      // Calculator: structured input with a result.
      for (final input in ['2^10', 'sin(30)+cos(60)', 'sqrt(3^2+4^2)']) {
        editor.replaceInput(row(input));
        await wait(tester, 150);
        editor.handleAction(const CommitAction());
        await wait(tester);
      }
      expect(
        container.read(historyProvider).entries.last.result,
        RationalValue.fromInt(5),
      );
      await shot('01-calculator-dark');
      await lightShot('07-calculator-light');

      // History with several calculations.
      await tester.tap(find.textContaining(l10n.historyShow));
      await wait(tester);
      await shot('05-history-dark');
      await tester.tap(find.byKey(const ValueKey('history:close')));
      await wait(tester);

      // Function of x: preview with mini graph, then table of values.
      editor.replaceInput(row('x^2-2'));
      await wait(tester, 1200);
      expect(find.byType(FunctionCard), findsOneWidget);
      await shot('03-function-dark');
      await tester.tap(find.byKey(const ValueKey('funcCard:table')));
      await wait(tester, 1000);
      // Row 0 is "earlier values", the value rows start at 1.
      expect(find.byKey(const ValueKey('tableRow:1')), findsOneWidget);
      await shot('04-table-dark');
      await tester.tap(find.byKey(const ValueKey('tableSheet:close')));
      await wait(tester);
      expect(find.byKey(const ValueKey('tableRow:1')), findsNothing);
      editor.replaceInput(const MathRow());

      // Graph: two functions, intersection selected.
      container.read(workspaceProvider.notifier)
        ..defineFunction('f', row('x^2-2'))
        ..defineFunction('g', row('x+1'));
      container.read(activeAreaProvider.notifier).showGraph();
      await wait(tester, 1500);
      expect(find.byType(GraphCanvas), findsOneWidget);
      container.read(graphSelectionProvider.notifier).select('f', 1);
      await wait(tester, 300);
      final pois = await tester.runAsync(
        () => container.read(poiProvider.future),
      );
      final cut = pois!.firstWhere(
        (poi) => poi.type == PoiType.intersection && poi.x > 0,
      );
      // x² − 2 = x + 1 at x = (1 + √13) / 2.
      expect(cut.x, closeTo(2.302775637731995, 1e-6));
      container
          .read(graphSelectionProvider.notifier)
          .select('f', cut.x, poi: cut);
      await wait(tester);
      // The card does not lie under the buttons at the top right.
      final card = tester.getRect(
        find.descendant(
          of: find.byType(PointCard),
          matching: find.byType(IntrinsicWidth),
        ),
      );
      for (final label in [l10n.graphResetView, l10n.graphOptions]) {
        final button = tester.getRect(find.bySemanticsLabel(label));
        expect(card.overlaps(button), isFalse, reason: label);
      }
      await shot('02-graph-dark');
      await lightShot('08-graph-light');

      // Fractions as on paper.
      container.read(activeAreaProvider.notifier).showCalculator();
      editor.replaceInput(row('1/3+1/6'));
      await wait(tester, 150);
      editor.handleAction(const CommitAction());
      await wait(tester);
      await shot('06-fractions-dark');
    });
  }
}
