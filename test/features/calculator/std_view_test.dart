import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/design/tokens.dart';
import 'package:vertex/design/typography.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/keypad/function_deck.dart';
import 'package:vertex/keypad/pickers.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors_test.dart' show contrast;
import '../../test_harness.dart';

/// Standard view: the history in a sheet, everything important on
/// Std/Sys.
void main() {
  Finder deckKey(String id) => find.byKey(ValueKey('key:$id'));

  Future<void> openHistory(WidgetTester tester) async {
    await tester.tap(find.textContaining('Show history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder inHistory(Finder matching) =>
      find.descendant(of: find.byType(HistoryStream), matching: matching);

  Future<void> pumpCalc(WidgetTester tester) =>
      pumpVxFrame(tester, const CalculatorPage(), locale: const Locale('en'));

  group('history toggle', () {
    testWidgets('toggle text has ≥ 4.5:1 contrast', (tester) async {
      await pumpCalc(tester);
      final text = tester.widget<Text>(find.text('Show history ▴'));
      expect(
        contrast(text.style!.color!, VxColors.light.bg),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('the history is not part of the page', (tester) async {
      await pumpCalc(tester);
      expect(find.byType(HistoryStream), findsNothing);
      expect(find.textContaining('Show history'), findsOneWidget);
    });

    testWidgets('the button opens the history as a sheet, ✕ closes it', (
      tester,
    ) async {
      await pumpCalc(tester);
      await openHistory(tester);
      expect(find.byType(HistoryStream), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('history:close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HistoryStream), findsNothing);
      expect(find.textContaining('Show history'), findsOneWidget);
    });
  });

  group('portrait 390×844 (whole app)', () {
    Future<void> pumpPhone(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(child: VertexApp()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> commit17plus5(WidgetTester tester) async {
      for (final id in ['d1', 'd7', 'plus', 'd5', 'equals']) {
        await tester.tap(deckKey(id));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('after = the current calculation stays in the display', (
      tester,
    ) async {
      await pumpPhone(tester);
      expect(find.byKey(const ValueKey('currentCalc')), findsNothing);
      await commit17plus5(tester);
      final entry = containerOf(tester).read(historyProvider).entries.single;
      // The input is empty, expression and result are above the input.
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        isEmpty,
      );
      expect(find.byKey(ValueKey('entry:${entry.id}')), findsOneWidget);
      expect(find.text('= 22').hitTestable(), findsOneWidget);
      final shown = tester.getRect(find.byKey(const ValueKey('currentCalc')));
      expect(shown.height, greaterThan(0));
      expect(find.byType(MathEditorView), findsNothing);
      // The sheet covers the display, so it lists the calculation too.
      await openHistory(tester);
      expect(find.byKey(const ValueKey('currentCalc')), findsOneWidget);
      expect(inHistory(find.text('= 22')), findsOneWidget);
    });

    testWidgets('AC discards the display, the history keeps the calculation', (
      tester,
    ) async {
      await pumpPhone(tester);
      await commit17plus5(tester);
      await tester.tap(deckKey('clear'));
      await tester.pump();
      expect(find.byKey(const ValueKey('currentCalc')), findsNothing);
      expect(containerOf(tester).read(historyProvider).entries, hasLength(1));
      expect(find.text('= 22'), findsNothing);
      // The calculation is in the history.
      await openHistory(tester);
      expect(find.text('= 22'), findsOneWidget);
    });

    testWidgets(
      'new input replaces the display, an operator calculates with ans',
      (tester) async {
        await pumpPhone(tester);
        await commit17plus5(tester);
        await tester.tap(deckKey('plus'));
        await tester.pump();
        expect(find.byKey(const ValueKey('currentCalc')), findsNothing);
        final row = containerOf(tester).read(calculatorEditorProvider).root;
        expect(row.nodes.first, isA<SymbolNode>());
      },
    );

    testWidgets('STO stores the result of the displayed calculation', (
      tester,
    ) async {
      await pumpPhone(tester);
      await commit17plus5(tester);
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .handleAction(const StoreAsAction('a'));
      await tester.pump(const Duration(milliseconds: 600));
      final a = containerOf(tester).read(workspaceProvider).variables['a'];
      expect(a?.value, RationalValue.fromInt(22));
    });

    testWidgets('⌫ brings the displayed calculation back for editing', (
      tester,
    ) async {
      await pumpPhone(tester);
      await commit17plus5(tester);
      await tester.tap(deckKey('backspace'));
      await tester.pump();
      final row = containerOf(tester).read(calculatorEditorProvider).root;
      expect(row.nodes, hasLength(4)); // 1 7 + 5
      expect(find.byKey(const ValueKey('currentCalc')), findsNothing);
    });

    testWidgets('keys stay the same size: tab change and after =', (
      tester,
    ) async {
      await pumpPhone(tester);
      final digit = tester.getRect(deckKey('d7'));
      final deck = tester.getRect(find.byType(FunctionDeck));
      expect(
        digit.height,
        inInclusiveRange(VxTokens.keyMinHeight, VxTokens.keyMaxHeight),
      );
      expect(
        tester.getSize(deckKey('sin')).height,
        closeTo(digit.height * VxTokens.deckKeyRatio, 0.01),
      );
      await tester.tap(find.byKey(const ValueKey('tab:sys')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(find.byType(FunctionDeck)), deck);
      expect(tester.getRect(deckKey('d7')), digit);
      await commit17plus5(tester);
      expect(find.byKey(const ValueKey('currentCalc')), findsOneWidget);
      expect(tester.getRect(deckKey('d7')), digit);
    });

    testWidgets('current calculation: result on its own line', (tester) async {
      await pumpPhone(tester);
      await commit17plus5(tester);
      final result = find.descendant(
        of: find.byKey(const ValueKey('currentCalc')),
        matching: find.byType(FormattedValueView),
      );
      expect(
        tester.widget<FormattedValueView>(result).fontSize,
        VxType.currentResult.fontSize,
      );
      expect(VxType.currentResult.fontSize, VxType.input.fontSize);
      final entry = containerOf(tester).read(historyProvider).entries.single;
      final expression = tester.getRect(
        find.byKey(ValueKey('entry:${entry.id}')),
      );
      final value = tester.getRect(result);
      expect(value.top, greaterThanOrEqualTo(expression.bottom));
      expect(value.right, closeTo(390 - 16, 0.5));
    });

    testWidgets('the history sheet leaves the keypad as it is', (tester) async {
      await pumpPhone(tester);
      await commit17plus5(tester);
      final keys = ['sin', 'd7', 'd0', 'equals'];
      final before = [for (final id in keys) tester.getRect(deckKey(id))];
      await openHistory(tester);
      expect(find.byType(HistoryStream), findsOneWidget);
      expect([for (final id in keys) tester.getRect(deckKey(id))], before);
      // Room for many calculations.
      expect(
        tester.getSize(find.byType(HistoryStream)).height,
        greaterThanOrEqualTo(600),
      );
    });
  });

  group('Std page', () {
    testWidgets('all important keys present', (tester) async {
      await pumpCalc(tester);
      // Second functions (sin⁻¹, eˣ, 10ˣ, e, %, RCL, ⁿ√□, log□(□), …)
      // are on SHIFT and have no key of their own; SHIFT itself is in
      // the toolbar.
      for (final id in [
        'frac',
        'root',
        'square',
        'power',
        'log',
        'ln',
        'shift',
        'y',
        'inverse',
        'x',
        'sin',
        'cos',
        'tan',
        'sto',
        'const',
        'lparen',
        'rparen',
        'pi',
        'sd',
        'ans',
      ]) {
        expect(deckKey(id), findsOneWidget, reason: id);
      }
    });

    testWidgets('STO stores via the letter picker', (tester) async {
      await pumpCalc(tester);
      await tester.tap(deckKey('d5'));
      await tester.pump();
      await tester.tap(deckKey('sto'));
      await tester.pump();
      final picker = tester.widget<LetterPicker>(find.byType(LetterPicker));
      expect(picker.mode, LetterPickerMode.store);
      await tester.tap(find.byKey(const ValueKey('letter:a')));
      await tester.pump();
      final container = containerOf(tester);
      expect(
        container.read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(5),
      );
      expect(find.byType(LetterPicker), findsNothing);
    });

    testWidgets('RCL inserts a variable', (tester) async {
      await pumpCalc(tester);
      final container = containerOf(tester);
      final row = switch (fromLinear('7')) {
        Ok(:final value) => value,
        Err(:final error) => throw StateError('fromLinear: $error'),
      };
      container
          .read(workspaceProvider.notifier)
          .defineVariable('a', row, RationalValue.fromInt(7));
      await tester.pump();
      // RCL = SHIFT + STO.
      await tester.tap(deckKey('shift'));
      await tester.pump();
      await tester.tap(deckKey('sto'));
      await tester.pump();
      final picker = tester.widget<LetterPicker>(find.byType(LetterPicker));
      expect(picker.mode, LetterPickerMode.insert);
      await tester.tap(find.byKey(const ValueKey('letter:a')));
      await tester.pump();
      final text = switch (toLinear(
        container.read(calculatorEditorProvider).root,
      )) {
        Ok(:final value) => value,
        Err(:final error) => throw StateError('toLinear: $error'),
      };
      expect(text, contains('a'));
    });

    testWidgets('CONST inserts a constant chip', (tester) async {
      await pumpCalc(tester);
      final container = containerOf(tester);
      await tester.tap(deckKey('const'));
      await tester.pumpAndSettle();
      expect(find.text('Constants'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('constrow:c')));
      await tester.pumpAndSettle();
      final result = container.read(calculatorEditorProvider.notifier).commit();
      expect(result.ok, isTrue);
      expect(
        container.read(historyProvider).entries.last.result,
        PhysicalConstants.byId('c')!.value,
      );
    });
  });

  group('Sys page', () {
    testWidgets('HEX/DEC set the display base', (tester) async {
      await pumpCalc(tester);
      final container = containerOf(tester);
      await tester.tap(find.text('Bases'));
      await tester.pumpAndSettle();
      await tester.tap(deckKey('hex'));
      await tester.pump();
      expect(container.read(settingsProvider).displayBase, 16);
      await tester.tap(deckKey('dec'));
      await tester.pump();
      expect(container.read(settingsProvider).displayBase, 10);
    });

    testWidgets('hex result in base 16', (tester) async {
      await pumpCalc(tester);
      await tester.tap(find.text('Bases'));
      await tester.pumpAndSettle();
      // Typed in decimal, then HEX: the literal stays decimal.
      await tester.tap(deckKey('d2'));
      await tester.tap(deckKey('d5'));
      await tester.tap(deckKey('d5'));
      await tester.tap(deckKey('hex'));
      await tester.pump();
      await tester.tap(deckKey('equals'));
      await tester.pump();
      expect(find.text('= FF₁₆'), findsOneWidget);
    });

    testWidgets('HEX: digits type literals with a prefix', (tester) async {
      await pumpCalc(tester);
      final container = containerOf(tester);
      await tester.tap(find.text('Bases'));
      await tester.pumpAndSettle();
      await tester.tap(deckKey('hex'));
      await tester.pump();
      await tester.tap(deckKey('ha'));
      await tester.tap(deckKey('hf'));
      await tester.tap(deckKey('plus'));
      await tester.tap(deckKey('d1'));
      await tester.pump();
      final result = container.read(calculatorEditorProvider.notifier).commit();
      expect(result.ok, isTrue);
      expect(
        container.read(historyProvider).entries.last.result,
        RationalValue.fromInt(176),
      );
    });

    testWidgets('conversion shows all number systems', (tester) async {
      await pumpCalc(tester);
      await tester.tap(find.text('Bases'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('basePanel')), findsOneWidget);
      await tester.tap(deckKey('d2'));
      await tester.tap(deckKey('d5'));
      await tester.tap(deckKey('d5'));
      await tester.pump();
      // The conversions follow the input while typing.
      expect(find.text('FF'), findsOneWidget);
      await tester.tap(deckKey('equals'));
      await tester.pump();
      expect(find.text('FF'), findsOneWidget);
      expect(find.text('377'), findsOneWidget);
      expect(find.text('1111\u20091111'), findsOneWidget);
      expect(find.text('DEC'), findsOneWidget); // only the key
      // A tap on a row selects the number system.
      await tester.tap(find.text('FF'));
      await tester.pump();
      expect(containerOf(tester).read(settingsProvider).displayBase, 16);
      expect(find.text('255'), findsOneWidget);
    });
  });
}
