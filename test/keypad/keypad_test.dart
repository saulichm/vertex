import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/tokens.dart';
import 'package:vertex/design/typography.dart';
import 'package:vertex/keypad/function_deck.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/keypad/vx_key.dart';
import 'package:vertex/state/active_editors.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/numeric_fields.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

void main() {
  Finder mainKey(String id) => find.byKey(ValueKey('key:$id'));

  group('full keypad', () {
    testWidgets('1+2= commits 3 to the history', (tester) async {
      await pumpVx(tester, const VertexKeypad.full());
      await tester.tap(mainKey('d1'));
      await tester.tap(mainKey('plus'));
      await tester.tap(mainKey('d2'));
      await tester.tap(mainKey('equals'));
      await tester.pumpAndSettle();
      final container = containerOf(tester);
      final history = container.read(historyProvider);
      expect(history.entries.single.kind, HistoryKind.calculation);
      expect(history.entries.single.result, RationalValue.fromInt(3));
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
    });

    // The UI is English, the decimal separator follows the device.
    testWidgets('the separator key follows the region of the device', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      tester.platformDispatcher.localeTestValue = const Locale('de', 'DE');
      await pumpVx(tester, const VertexKeypad.full());
      final de = tester.widget<VxKey>(mainKey('separator'));
      expect((de.spec.label as TextLabel).text, ',');

      tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
      await pumpVx(tester, const SizedBox());
      await pumpVx(tester, const VertexKeypad.full());
      final en = tester.widget<VxKey>(mainKey('separator'));
      expect((en.spec.label as TextLabel).text, '.');
    });

    testWidgets('⌫ deletes, AC clears (undoable)', (tester) async {
      await pumpVx(tester, const VertexKeypad.full());
      final editor = containerOf(tester)
          .read(calculatorEditorProvider.notifier);
      expect(editor, isNotNull);
      await tester.tap(mainKey('d1'));
      await tester.tap(mainKey('d2'));
      await tester.pump();
      await tester.tap(mainKey('backspace'));
      await tester.pump();
      expect(containerOf(tester).read(calculatorEditorProvider).root.length, 1);
      await tester.tap(mainKey('clear'));
      await tester.pump();
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        isEmpty,
      );
    });

    testWidgets('structure templates create nodes', (tester) async {
      await pumpVx(tester, const VertexKeypad.full());
      await tester.tap(mainKey('d3'));
      await tester.tap(mainKey('frac'));
      await tester.pump();
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      final frac = root.nodes.single as FractionNode;
      expect((frac.numerator.nodes.single as CharNode).char, '3');
    });
  });

  group('key styles', () {
    testWidgets('all four operators share the operator style', (tester) async {
      await pumpVx(tester, const VertexKeypad.full());
      for (final id in ['mul', 'div', 'plus', 'minus']) {
        expect(
          tester.widget<VxKey>(mainKey(id)).textStyle,
          VxType.keyOperator,
          reason: id,
        );
      }
      expect(tester.widget<VxKey>(mainKey('d7')).textStyle, VxType.keyDigit);
    });
  });

  group('system text size', () {
    testWidgets('key labels do not scale (concept 9.3)', (tester) async {
      Future<Size> labelSize(double scale) async {
        await tester.pumpWidget(const SizedBox());
        await pumpVx(
          tester,
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const VertexKeypad.full(),
          ),
        );
        return tester.getSize(
          find.descendant(of: mainKey('d7'), matching: find.text('7')),
        );
      }

      expect(await labelSize(1.3), await labelSize(1.0));
    });
  });

  group('editor of the host', () {
    testWidgets('a keypad types into its own editor, whatever else is open', (
      tester,
    ) async {
      await pumpVx(
        tester,
        const Row(
          children: [
            Expanded(
              child: KeyedSubtree(
                key: ValueKey('detailPad'),
                child: VertexKeypad.full(target: EditorTarget.detail),
              ),
            ),
            Expanded(
              child: KeyedSubtree(
                key: ValueKey('calcPad'),
                child: VertexKeypad.full(),
              ),
            ),
          ],
        ),
      );
      Finder keyIn(String pad, String id) =>
          find.descendant(of: find.byKey(ValueKey(pad)), matching: mainKey(id));
      await tester.tap(keyIn('detailPad', 'd1'));
      await tester.tap(keyIn('calcPad', 'd2'));
      await tester.pump();
      final container = containerOf(tester);
      expect(container.read(detailEditorProvider).root.nodes, const [
        CharNode('1'),
      ]);
      expect(container.read(calculatorEditorProvider).root.nodes, const [
        CharNode('2'),
      ]);
    });

    testWidgets('a keypad holds the hardware keyboard while it is shown', (
      tester,
    ) async {
      await pumpVx(
        tester,
        const VertexKeypad.full(target: EditorTarget.detail),
      );
      final editors = containerOf(tester).read(activeEditorsProvider);
      expect(editors.target, EditorTarget.detail);
      await pumpVx(tester, const VertexKeypad.full());
      expect(editors.target, EditorTarget.calculator);
    });
  });

  group('numeric variant', () {
    testWidgets('no deck, Ans disabled, ✓ confirms', (tester) async {
      var confirmed = false;
      await pumpVx(
        tester,
        VertexKeypad.numeric(
          target: EditorTarget.range,
          onConfirm: () => confirmed = true,
        ),
      );
      expect(find.byType(PageView), findsNothing);
      expect(find.text('Wiss'), findsNothing);
      // `Ans` has no effect …
      await tester.tap(mainKey('ans'));
      await tester.pump();
      expect(containerOf(tester).read(rangeFieldsProvider).fields.first, '');
      // … digits do, `✓` confirms.
      await tester.tap(mainKey('d5'));
      await tester.tap(mainKey('equals'));
      await tester.pump();
      expect(containerOf(tester).read(rangeFieldsProvider).fields.first, '5');
      // The keys type into the fields of the host, not into the calculator.
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        isEmpty,
      );
      expect(confirmed, isTrue);
    });

    testWidgets('keys without a meaning in a number field are disabled', (
      tester,
    ) async {
      await pumpVx(
        tester,
        const VertexKeypad.numeric(target: EditorTarget.range),
      );
      bool enabled(String id) =>
          tester.widget<VxKey>(find.byKey(ValueKey('key:$id'))).spec.enabled;
      for (final id in ['mul', 'div', 'plus', 'sciexp', 'ans']) {
        expect(enabled(id), isFalse, reason: id);
      }
      for (final id in ['left', 'right']) {
        expect(enabled(id), isFalse, reason: id);
      }
      for (final id in ['d7', 'minus', 'separator', 'backspace', 'clear']) {
        expect(enabled(id), isTrue, reason: id);
      }
      // Undo does nothing in a number field.
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .handleAction(const InsertCharAction('1'));
      await tester.tap(find.text('↶'));
      await tester.pump();
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        hasLength(1),
      );
    });

    testWidgets('the full keypad keeps them enabled', (tester) async {
      await pumpVx(tester, const VertexKeypad.full());
      for (final id in ['mul', 'div', 'plus', 'sciexp', 'left', 'right']) {
        expect(
          tester.widget<VxKey>(find.byKey(ValueKey('key:$id'))).spec.enabled,
          isTrue,
          reason: id,
        );
      }
    });
  });

  group('key dimensions (unit u)', () {
    test('u follows the key width (× 0.95)', () {
      final m = KeypadMetrics.fit(width: 390);
      // (390 − 2 × 12 − 4 × 8) / 5 × 0,95
      expect(m.unit, closeTo(63.46, 0.01));
      expect(m.deckRowHeight, closeTo(m.unit * 0.75, 1e-9));
      expect(m.mainFieldHeight, closeTo(4 * m.unit + 24, 1e-9));
    });

    test('u is limited to 52–72 dp', () {
      expect(KeypadMetrics.fit(width: 320).unit, VxTokens.keyMinHeight);
      expect(KeypadMetrics.fit(width: 800).unit, VxTokens.keyMaxHeight);
    });

    test('too little height: u shrinks until the keypad fits', () {
      final ideal = KeypadMetrics.fit(width: 390);
      final fitted = KeypadMetrics.fit(
        width: 390,
        maxHeight: ideal.height - 50,
      );
      expect(fitted.unit, lessThan(ideal.unit));
      expect(fitted.height, closeTo(ideal.height - 50, 1e-9));
    });

    testWidgets('keys have height u or 0.75 u, the keypad sits at the bottom', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Fixed surface as in the editors (expanded).
      await pumpVx(tester, const SizedBox.expand(child: VertexKeypad.full()));
      final m = KeypadMetrics.fit(width: 390);
      for (final id in ['d7', 'd0', 'equals', 'clear']) {
        expect(
          tester.getSize(mainKey(id)).height,
          closeTo(m.unit, 0.01),
          reason: id,
        );
      }
      for (final id in ['frac', 'sin', 'sto']) {
        expect(
          tester.getSize(mainKey(id)).height,
          closeTo(m.deckRowHeight, 0.01),
          reason: id,
        );
      }
      // The keypad only takes its height and sits flush at the bottom.
      final bottom = tester.getBottomLeft(find.byType(Scaffold)).dy;
      expect(tester.getBottomLeft(mainKey('d0')).dy, closeTo(bottom, 0.01));
      expect(
        tester.getTopLeft(find.byType(FunctionDeck)).dy,
        greaterThan(bottom - m.height - 0.01),
      );
    });
  });
}
