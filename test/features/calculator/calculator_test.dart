import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/layout.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

void main() {
  Future<void> pumpCalc(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) => pumpVxFrame(tester, const CalculatorPage(), locale: locale);

  Finder key(String id) => find.byKey(ValueKey('key:$id'));

  Future<void> tapKey(WidgetTester tester, String id) async {
    await tester.tap(key(id));
    await tester.pump();
  }

  /// Opens the history sheet (older entries and the examples are there;
  /// the last calculation is in the display as well).
  Future<void> showHistory(WidgetTester tester) async {
    await tester.tap(find.textContaining('Show history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('UC1 quick calculation', () {
    testWidgets('12×4.5 shows the result only after =', (tester) async {
      await pumpCalc(tester);
      for (final id in ['d1', 'd2', 'mul', 'd4', 'separator', 'd5']) {
        await tapKey(tester, id);
      }
      // No result appears while typing.
      expect(find.text('= 54'), findsNothing);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final history = containerOf(tester).read(historyProvider);
      expect(history.entries.single.result, RationalValue.fromInt(54));
      expect(find.text('= 54'), findsOneWidget);
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        isEmpty,
      );
      // The examples are gone.
      expect(find.textContaining('Graph', findRichText: true), findsNothing);
    });
  });

  group('UC2 continue with the result', () {
    testWidgets('÷2 after a commit becomes ans÷2', (tester) async {
      await pumpCalc(tester);
      for (final id in ['d1', 'plus', 'd2', 'equals']) {
        await tapKey(tester, id);
      }
      await tester.pump(const Duration(milliseconds: 300));
      for (final id in ['div', 'd2']) {
        await tapKey(tester, id);
      }
      expect(find.text('= 1,5'), findsNothing);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final history = containerOf(tester).read(historyProvider);
      expect(history.entries.length, 2);
      expect(
        history.entries.last.result,
        RationalValue(BigInt.from(3), BigInt.from(2)),
      );
    });
  });

  group('UC3 fraction and root', () {
    testWidgets('1/x+2 creates a real fraction', (tester) async {
      await pumpCalc(tester);
      for (final id in ['d1', 'frac', 'x', 'plus', 'd2']) {
        await tapKey(tester, id);
      }
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      expect(root.nodes[0], isA<FractionNode>());
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      // Free x → function entry.
      final history = containerOf(tester).read(historyProvider);
      expect(history.entries.single.kind, HistoryKind.function);
      expect(find.text('Function of x'), findsOneWidget);
    });

    testWidgets('√9 with the cursor in the radicand', (tester) async {
      await pumpCalc(tester);
      await tapKey(tester, 'root');
      await tapKey(tester, 'd9');
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('= 3'), findsOneWidget);
    });
  });

  group('UC4 trigonometry', () {
    testWidgets('sin(30) in DEG is exactly 0.5', (tester) async {
      await pumpCalc(tester);
      await tapKey(tester, 'sin');
      await tapKey(tester, 'd3');
      await tapKey(tester, 'd0');
      await tester.tap(find.byKey(const ValueKey('key:right')));
      await tester.pump();
      expect(find.text('= 0,5'), findsNothing);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final history = containerOf(tester).read(historyProvider);
      expect(
        history.entries.single.result,
        RationalValue(BigInt.one, BigInt.from(2)),
      );
    });
  });

  group('UC10 edit an old calculation', () {
    testWidgets('tap loads the expression, change, = commits anew', (
      tester,
    ) async {
      await pumpCalc(tester);
      for (final id in ['d1', 'plus', 'd2', 'equals']) {
        await tapKey(tester, id);
      }
      await tester.pump(const Duration(milliseconds: 300));
      final id = containerOf(tester).read(historyProvider).entries.single.id;
      await tester.tap(find.byKey(ValueKey('entry:$id')));
      await tester.pump();
      expect(containerOf(tester).read(calculatorEditorProvider).root.length, 3);
      await tapKey(tester, 'plus');
      await tapKey(tester, 'd4');
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final history = containerOf(tester).read(historyProvider);
      expect(history.entries.length, 2);
      expect(history.entries.last.result, RationalValue.fromInt(7));
    });
  });

  group('errors', () {
    testWidgets('shows a message, no commit, the input stays', (tester) async {
      await pumpCalc(tester);
      await tapKey(tester, 'd1');
      await tapKey(tester, 'plus');
      await tapKey(tester, 'equals');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Incomplete expression'), findsOneWidget);
      expect(containerOf(tester).read(historyProvider).entries, isEmpty);
      expect(containerOf(tester).read(calculatorEditorProvider).root.length, 2);
      await tapKey(tester, 'd2');
      expect(find.text('Incomplete expression'), findsNothing);
    });
  });

  group('preview', () {
    testWidgets('a single number shows no preview', (tester) async {
      await pumpCalc(tester);
      await tapKey(tester, 'd5');
      expect(find.text('= 5'), findsNothing);
    });

    testWidgets('a definition shows "Defines a"', (tester) async {
      await pumpCalc(tester);
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .handleAction(const InsertCharAction('a'));
      // ≔ = SHIFT + x.
      await tapKey(tester, 'shift');
      await tapKey(tester, 'x');
      await tapKey(tester, 'd5');
      expect(find.text('Defines a'), findsOneWidget);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final history = containerOf(tester).read(historyProvider);
      expect(history.entries.single.kind, HistoryKind.variableDefinition);
      expect(find.text('Variable'), findsOneWidget);
    });
  });

  group('result representation', () {
    testWidgets('tap toggles between standard and fraction', (tester) async {
      await pumpCalc(tester);
      for (final id in ['d1', 'div', 'd2', 'equals']) {
        await tapKey(tester, id);
      }
      await tester.pump(const Duration(milliseconds: 300));
      DisplayOverride? display() =>
          containerOf(tester).read(historyProvider).entries.single.display;
      expect(display(), isNull);

      Future<void> tapResult() async {
        // Result zone: right side of the card.
        final rect = tester.getRect(
          find.descendant(
            of: find.byType(HistoryEntryCard).first,
            matching: find.byType(FormattedValueView),
          ),
        );
        await tester.tapAt(Offset(rect.right - 30, rect.center.dy));
        await tester.pump();
      }

      // 1/2 is shown as 0.5: the first tap visibly shows the fraction
      // (previously "decimal" came first, visually identical, which
      // looked broken).
      await tapResult();
      expect(display(), DisplayOverride.fraction);
      await tapResult();
      expect(display(), isNull);
    });

    testWidgets('with "Prefer fractions" a tap switches to decimal', (
      tester,
    ) async {
      await pumpCalc(tester);
      containerOf(tester)
          .read(settingsProvider.notifier)
          .setPreferFractions(true);
      for (final id in ['d1', 'div', 'd3', 'equals']) {
        await tapKey(tester, id);
      }
      await tester.pump(const Duration(milliseconds: 300));
      final notifier = containerOf(tester).read(historyProvider.notifier);
      final entry = containerOf(tester).read(historyProvider).entries.single;
      notifier.cycleDisplay(entry.id);
      expect(
        containerOf(tester).read(historyProvider).entries.single.display,
        DisplayOverride.decimal,
      );
    });

    testWidgets('integer in HEX: tap shows decimal', (tester) async {
      await pumpCalc(tester);
      final container = containerOf(tester);
      for (final id in ['d2', 'd5', 'd5', 'equals']) {
        await tapKey(tester, id);
      }
      await tester.pump(const Duration(milliseconds: 300));
      container.read(settingsProvider.notifier).setDisplayBase(16);
      final entry = container.read(historyProvider).entries.single;
      container.read(historyProvider.notifier).cycleDisplay(entry.id);
      expect(
        container.read(historyProvider).entries.single.display,
        DisplayOverride.decimal,
      );
      final formatted = Formatter.format(
        entry.result!,
        const FormatSettings(radix: 16),
        override: DisplayOverride.decimal,
      );
      expect(formatted.toDisplayString(), '= 255');
      // Decimal without an alternative: a tap changes nothing.
      container.read(settingsProvider.notifier).setDisplayBase(10);
      container.read(historyProvider.notifier).cycleDisplay(entry.id);
      container.read(historyProvider.notifier).cycleDisplay(entry.id);
      expect(container.read(historyProvider).entries.single.display, isNull);
    });
  });

  group('value chips follow the number settings', () {
    Future<ProviderContainer> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: VertexApp(locale: Locale('en'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
    }

    List<String> texts(LayoutBox box) => switch (box) {
      TextBox(:final text) => [text],
      RowBox(:final children) => [for (final c in children) ...texts(c.box)],
      FreeBox(:final children) => [for (final c in children) ...texts(c.box)],
      _ => const [],
    };

    /// Text runs painted by the [MathView] that [finder] finds.
    List<String> painted(WidgetTester tester, Finder finder) =>
        texts(tester.renderObject<MathRenderObject>(finder).currentLayout!.box);

    final input = find.descendant(
      of: find.byType(MathEditorView),
      matching: find.byType(MathView),
    );
    final threeHalves = RationalValue(BigInt.from(3), BigInt.from(2));

    testWidgets('separator "Comma" on an English device', (tester) async {
      final container = await pumpApp(tester);
      container
          .read(calculatorEditorProvider.notifier)
          .insertValueChip(threeHalves);
      await tester.pump();
      expect(painted(tester, input.first), ['1.5']);
      container
          .read(settingsProvider.notifier)
          .setSeparator(DecimalSeparatorPref.comma);
      await tester.pump();
      expect(painted(tester, input.first), ['1,5']);
    });

    testWidgets('a chip stays decimal in another display base', (tester) async {
      final container = await pumpApp(tester);
      container
          .read(calculatorEditorProvider.notifier)
          .insertValueChip(RationalValue.fromInt(255));
      container.read(settingsProvider.notifier).setDisplayBase(16);
      await tester.pump();
      expect(painted(tester, input.first), ['255']);
    });

    testWidgets('format mode, digits and grouping', (tester) async {
      final container = await pumpApp(tester);
      final settings = container.read(settingsProvider.notifier);
      container
          .read(calculatorEditorProvider.notifier)
          .insertValueChip(RationalValue.fromInt(1234567));
      await tester.pump();
      expect(painted(tester, input.first), ['1\u2009234\u2009567']);
      settings.setDigitGrouping(false);
      await tester.pump();
      expect(painted(tester, input.first), ['1234567']);
      settings
        ..setFormatMode(NumberFormatMode.fix)
        ..setFormatDigits(2);
      await tester.pump();
      expect(painted(tester, input.first), ['1234567.00']);
    });

    testWidgets('"System" follows the device region, not only German', (
      tester,
    ) async {
      tester.platformDispatcher.localeTestValue = const Locale('fr', 'FR');
      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final container = await pumpApp(tester);
      container
          .read(calculatorEditorProvider.notifier)
          .insertValueChip(threeHalves);
      await tester.pump();
      expect(painted(tester, input.first), ['1,5']);
    });

    testWidgets('a chip in a history card', (tester) async {
      final container = await pumpApp(tester);
      container.read(settingsProvider.notifier)
        ..setSeparator(DecimalSeparatorPref.comma)
        ..setFormatMode(NumberFormatMode.fix)
        ..setFormatDigits(2);
      final entry = container
          .read(historyProvider.notifier)
          .addEntry(
            kind: HistoryKind.calculation,
            input: MathRow([ValueChipNode(value: threeHalves)]),
            result: threeHalves,
            angleMode: AngleMode.deg,
          );
      await tester.pump();
      await showHistory(tester);
      await tester.pump();
      expect(painted(tester, find.byKey(ValueKey('entry:${entry.id}'))), [
        '1,50',
      ]);
      // The result next to it reads the same.
      expect(find.text('= 1,50'), findsOneWidget);
    });
  });

  group('collapse', () {
    testWidgets('handle collapses, tap on the input expands', (tester) async {
      await pumpCalc(tester);
      final grip = tester.getCenter(find.byKey(const ValueKey('grip')));
      final down = await tester.startGesture(grip);
      await down.moveBy(const Offset(0, 30));
      await down.up();
      await tester.pump();
      expect(key('d1'), findsNothing);
      expect(find.text('More'), findsOneWidget);
      await tester.tap(find.byType(MathEditorView));
      await tester.pump();
      expect(key('d1'), findsOneWidget);
    });
  });

  group('examples', () {
    testWidgets('tap loads an example into the input', (tester) async {
      await pumpCalc(tester);
      await showHistory(tester);
      expect(find.byKey(const ValueKey('example:0')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('example:0')));
      await tester.pump();
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      expect(root.nodes[0], isA<FractionNode>());
    });
  });

  group('overwrite', () {
    testWidgets('snackbar with undo restores', (tester) async {
      await pumpCalc(tester);
      Future<void> defineA(String digit) async {
        containerOf(tester)
            .read(calculatorEditorProvider.notifier)
            .handleAction(const InsertCharAction('a'));
        await tapKey(tester, 'shift');
        await tapKey(tester, 'x');
        await tapKey(tester, digit);
        await tapKey(tester, 'equals');
        await tester.pump(const Duration(milliseconds: 300));
      }

      await defineA('d1');
      expect(find.textContaining('aktualisiert'), findsNothing);
      await defineA('d2');
      expect(find.text('“a” updated (was 1)'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pump();
      final workspace = containerOf(tester).read(workspaceProvider);
      expect(workspace.variables['a']!.value, RationalValue.fromInt(1));
    });
  });

  group('tip', () {
    testWidgets('the first exponent shows the tip exactly once', (
      tester,
    ) async {
      await pumpCalc(tester);
      for (final id in ['d2', 'power', 'd3', 'right', 'equals']) {
        if (id == 'right') {
          await tester.tap(find.byKey(const ValueKey('key:right')));
          await tester.pump();
        } else {
          await tapKey(tester, id);
        }
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Use ▶ to leave the exponent.'), findsOneWidget);
    });
  });

  group('angle mode', () {
    testWidgets('chip toggles DEG/RAD with the setting', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: VertexApp(locale: Locale('en'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('DEG'), findsOneWidget);
      await tester.tap(find.text('DEG'));
      await tester.pump();
      expect(find.text('RAD'), findsOneWidget);
      final container = containerOf(tester);
      expect(container.read(settingsProvider).angleMode, AngleMode.rad);
    });
  });
}
