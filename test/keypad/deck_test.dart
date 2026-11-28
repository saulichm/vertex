import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/keypad/function_deck.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/keypad/pickers.dart';
import 'package:vertex/keypad/shift.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/keypad/vx_key.dart';
import 'package:vertex/state/deck_page.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

void main() {
  Future<void> pumpPad(WidgetTester tester) =>
      pumpVx(tester, const VertexKeypad.full(), locale: const Locale('en'));

  Finder deckKey(String id) => find.byKey(ValueKey('key:$id'));

  Future<void> toMore(WidgetTester tester) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
  }

  /// `RCL` = SHIFT + `STO` (start page).
  Future<void> recall(WidgetTester tester) async {
    await tester.tap(deckKey('shift'));
    await tester.pump();
    await tester.tap(deckKey('sto'));
    await tester.pumpAndSettle();
  }

  group('page change', () {
    testWidgets('a swipe changes the page', (tester) async {
      await pumpPad(tester);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 800);
      await tester.pumpAndSettle();
      expect(containerOf(tester).read(deckPageProvider), 1);
    });

    testWidgets('a tab tap changes the page', (tester) async {
      await pumpPad(tester);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(containerOf(tester).read(deckPageProvider), 2);
    });

    testWidgets('deck and key height stay when the page changes', (
      tester,
    ) async {
      await pumpPad(tester);
      final deck = tester.getRect(find.byType(FunctionDeck));
      final digit = tester.getRect(deckKey('d7'));
      final std = tester.getSize(deckKey('sin')).height;
      for (final tab in ['Bases', 'More']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(FunctionDeck)), deck, reason: tab);
        expect(tester.getRect(deckKey('d7')), digit, reason: tab);
      }
      // Same row height, first row at the top of the deck.
      expect(tester.getSize(deckKey('ncr')).height, std);
      expect(tester.getTopLeft(deckKey('ncr')).dy, deck.top);
    });

    testWidgets('the page stays when the keypad is built again', (
      tester,
    ) async {
      await pumpPad(tester);
      containerOf(tester).read(deckPageProvider.notifier).show(2);
      // Rebuild (new controller instance).
      await pumpVx(tester, const VertexKeypad.full());
      expect(deckKey('funcf'), findsOneWidget);
    });
  });

  group('deck keys', () {
    testWidgets('tap up triggers the function', (tester) async {
      await pumpPad(tester);
      await tester.tap(deckKey('sin'));
      await tester.pump();
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      expect(root.nodes.single, isA<FuncNode>());
      expect((root.nodes.single as FuncNode).function, const BuiltinRef('sin'));
    });
  });

  group('SHIFT (second function)', () {
    MathRow root(WidgetTester tester) =>
        containerOf(tester).read(calculatorEditorProvider).root;
    bool armed(WidgetTester tester) => containerOf(tester).read(shiftProvider);

    Future<void> tap(WidgetTester tester, String id) async {
      await tester.tap(deckKey(id));
      await tester.pump();
    }

    testWidgets('SHIFT + sin inserts sin⁻¹ and releases SHIFT', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'shift');
      expect(armed(tester), isTrue);
      await tap(tester, 'sin');
      expect(
        (root(tester).nodes.single as FuncNode).function,
        const BuiltinRef('asin'),
      );
      expect(armed(tester), isFalse);
      // After that the main function again (in the argument of sin⁻¹).
      await tap(tester, 'sin');
      final asin = root(tester).nodes.single as FuncNode;
      expect(
        (asin.args.single.nodes.single as FuncNode).function,
        const BuiltinRef('sin'),
      );
    });

    testWidgets('SHIFT + a key without a second function: main function', (
      tester,
    ) async {
      await pumpPad(tester);
      await tap(tester, 'shift');
      await tap(tester, 'd7');
      expect(root(tester).nodes.single, const CharNode('7'));
      expect(armed(tester), isFalse);
    });

    testWidgets('SHIFT + ) changes the sign and releases SHIFT', (
      tester,
    ) async {
      await pumpPad(tester);
      await tap(tester, 'd5');
      await tap(tester, 'shift');
      await tap(tester, 'rparen');
      expect(root(tester).nodes.first, const CharNode('−'));
      expect(armed(tester), isFalse);
      await tap(tester, 'shift');
      await tap(tester, 'rparen');
      expect(root(tester).nodes.single, const CharNode('5'));
    });

    testWidgets(
      'SHIFT + CONST opens the math constants and inserts φ structured',
      (tester) async {
        await pumpPad(tester);
        await tap(tester, 'shift');
        await tap(tester, 'const');
        await tester.pumpAndSettle();
        expect(find.text('Mathematical constants'), findsOneWidget);
        expect(armed(tester), isFalse);
        await tester.tap(find.byKey(const ValueKey('mathconst:phi')));
        await tester.pumpAndSettle();
        expect(find.text('Mathematical constants'), findsNothing);
        expect(root(tester).nodes.single, isA<FractionNode>());
        final linear = (toLinear(root(tester)) as Ok<String, MathError>).value;
        expect(linear, contains('sqrt(5)'));
      },
    );

    testWidgets('τ stays one operand directly after a number', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'd3');
      await tap(tester, 'shift');
      await tap(tester, 'const');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mathconst:tau')));
      await tester.pumpAndSettle();
      expect(root(tester).nodes, hasLength(2));
      expect(root(tester).nodes.first, const CharNode('3'));
      expect(root(tester).nodes.last, isA<ParenNode>());
    });

    testWidgets('a tab tap keeps SHIFT armed, like a swipe', (tester) async {
      await pumpPad(tester);
      await tester.tap(deckKey('shift'));
      await tester.pump();
      await toMore(tester);
      expect(containerOf(tester).read(shiftProvider), isTrue);
      await tester.tap(deckKey('ncr'));
      await tester.pump();
      expect(containerOf(tester).read(shiftProvider), isFalse);
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      expect((root.nodes.single as FuncNode).function, const BuiltinRef('nPr'));
    });

    testWidgets('undo releases SHIFT like any other key', (tester) async {
      await pumpPad(tester);
      await tester.tap(deckKey('shift'));
      await tester.pump();
      await tester.tap(find.text('↶'));
      await tester.pump();
      expect(containerOf(tester).read(shiftProvider), isFalse);
    });

    testWidgets('SHIFT twice releases again', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'shift');
      await tap(tester, 'shift');
      expect(armed(tester), isFalse);
      await tap(tester, 'pi');
      expect(root(tester).nodes.single, const SymbolNode(SymbolKind.pi));
    });

    testWidgets('SHIFT + π inserts e, SHIFT + √□ gives ⁿ√□', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'shift');
      await tap(tester, 'pi');
      expect(root(tester).nodes.single, const SymbolNode(SymbolKind.e));
      await tap(tester, 'clear');
      await tap(tester, 'shift');
      await tap(tester, 'root');
      expect((root(tester).nodes.single as RootNode).index, isNotNull);
    });

    testWidgets('SHIFT + x² gives x³, SHIFT + x gives ≔', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'd2');
      await tap(tester, 'shift');
      await tap(tester, 'square');
      final sup = root(tester).nodes.last as SupNode;
      expect(sup.exponent.nodes.single, const CharNode('3'));
      await tap(tester, 'clear');
      await tap(tester, 'shift');
      await tap(tester, 'x');
      expect(root(tester).nodes.single, const SymbolNode(SymbolKind.assign));
    });

    testWidgets('SHIFT + f redefines f', (tester) async {
      await pumpPad(tester);
      await toMore(tester);
      // `x²` is already in the input and becomes the body.
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .handleAction(const InsertCharAction('x'));
      await tap(tester, 'shift');
      await tap(tester, 'funcf');
      final nodes = root(tester).nodes;
      expect(isDefinitionHead(root(tester)), isTrue);
      expect(definitionHeadName(root(tester)), 'f');
      expect(nodes.last, const CharNode('x'));
    });

    testWidgets('SHIFT + STO opens RCL (insert)', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'shift');
      await tap(tester, 'sto');
      final picker = tester.widget<LetterPicker>(find.byType(LetterPicker));
      expect(picker.mode, LetterPickerMode.insert);
      expect(armed(tester), isFalse);
    });

    testWidgets('holding triggers the second function directly', (
      tester,
    ) async {
      await pumpPad(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(deckKey('cos')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up();
      await tester.pump();
      expect(
        (root(tester).nodes.single as FuncNode).function,
        const BuiltinRef('acos'),
      );
    });

    testWidgets('an armed SHIFT is highlighted', (tester) async {
      await pumpPad(tester);
      Color? fill() =>
          (tester
                      .widget<AnimatedContainer>(
                        find.descendant(
                          of: deckKey('shift'),
                          matching: find.byType(AnimatedContainer),
                        ),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      // SHIFT is in the toolbar (no surface, outlined in gold).
      expect(fill(), Colors.transparent);
      await tap(tester, 'shift');
      await tester.pump(const Duration(milliseconds: 100));
      expect(fill(), VxColors.light.keyShift);
    });

    testWidgets('Ans inserts the last result', (tester) async {
      await pumpPad(tester);
      await tap(tester, 'ans');
      expect(root(tester).nodes.single, const SymbolNode(SymbolKind.ans));
    });
  });

  group('store and recall', () {
    testWidgets('More contains f/g/h', (tester) async {
      await pumpPad(tester);
      await toMore(tester);
      for (final id in ['funcf', 'funcg', 'funch', 'ncr', 'sinh']) {
        expect(deckKey(id), findsOneWidget, reason: id);
      }
    });

    testWidgets('RCL inserts letters and closes', (tester) async {
      await pumpPad(tester);
      await recall(tester);
      expect(find.byKey(const ValueKey('letter:k')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('letter:k')));
      await tester.pumpAndSettle();
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      expect((root.nodes.single as CharNode).char, 'k');
      expect(find.byKey(const ValueKey('letter:k')), findsNothing);
    });

    testWidgets('picker cells are key-shaped, as high as a deck key', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpPad(tester);
      containerOf(tester)
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            const MathRow([CharNode('1')]),
            RationalValue.fromInt(1),
          );
      final deckKey = tester.getSize(find.byKey(const ValueKey('key:sin')));
      await tester.tap(find.byKey(const ValueKey('key:sto')));
      await tester.pump();
      final cell = tester.getSize(find.byKey(const ValueKey('letter:b')));
      expect(cell.height, greaterThanOrEqualTo(deckKey.height - 0.5));
      final a = tester.widget<VxKey>(find.byKey(const ValueKey('letter:a')));
      final b = tester.widget<VxKey>(find.byKey(const ValueKey('letter:b')));
      expect(a.spec.kind, KeyKind.op);
      expect(b.spec.kind, KeyKind.deck);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('letter:a'))).label,
        'a, defined',
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('letter:b'))).label,
        'b',
      );
      handle.dispose();
    });

    testWidgets('✕ closes the picker without inserting', (tester) async {
      await pumpPad(tester);
      await recall(tester);
      await tester.tap(find.byKey(const ValueKey('letter:close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('letter:a')), findsNothing);
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        isEmpty,
      );
    });

    testWidgets('STO stores under the selected name', (tester) async {
      await pumpPad(tester);
      final editor = containerOf(tester)
          .read(calculatorEditorProvider.notifier);
      editor.handleAction(const InsertCharAction('3'));
      editor.handleAction(const InsertCharAction('×'));
      editor.handleAction(const InsertCharAction('4'));
      await tester.tap(deckKey('sto'));
      await tester.pumpAndSettle();
      // A tap on a stores and closes immediately.
      await tester.tap(find.byKey(const ValueKey('letter:a')));
      await tester.pumpAndSettle();
      final workspace = containerOf(tester).read(workspaceProvider);
      expect(workspace.variables['a']!.value, RationalValue.fromInt(12));
      expect(
        containerOf(tester).read(calculatorEditorProvider).root.nodes,
        isEmpty,
      );
    });

    testWidgets('STO stores under the selected name with one tap', (
      tester,
    ) async {
      await pumpPad(tester);
      final editor = containerOf(tester)
          .read(calculatorEditorProvider.notifier);
      editor.handleAction(const InsertCharAction('5'));
      await tester.tap(deckKey('sto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('letter:m')));
      await tester.pump();
      final workspace = containerOf(tester).read(workspaceProvider);
      expect(workspace.variables.containsKey('m'), isTrue);
      expect(workspace.variables.containsKey('a'), isFalse);
    });
  });
}
