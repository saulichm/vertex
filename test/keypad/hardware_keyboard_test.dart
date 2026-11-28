import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/app_shell.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/widgets/vx_sheet.dart';
import 'package:vertex/features/library/definition_detail.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/state/active_editors.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/numeric_fields.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

Future<void> pumpKeys(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(child: VertexApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

EditorState editorOf(WidgetTester tester) =>
    containerOf(tester).read(calculatorEditorProvider);

String debugOf(WidgetTester tester) => debugString(editorOf(tester));

/// Mocked clipboard (read/write via [_clipboard]).
String? _clipboard;
void mockClipboard() {
  _clipboard = null;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          _clipboard = (call.arguments as Map)['text'] as String?;
          return null;
        }
        if (call.method == 'Clipboard.getData') {
          return {'text': _clipboard};
        }
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

void main() {
  group('hardware keyboard (6.7)', () {
    testWidgets('digits and operators', (tester) async {
      await pumpKeys(tester);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit2), isTrue);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.asterisk,
        physicalKey: PhysicalKeyboardKey.digit8,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.add,
        physicalKey: PhysicalKeyboardKey.numpadAdd,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump();
      expect(debugOf(tester), '2×x+1|');
    });

    testWidgets('/ creates a fraction, ^ a power', (tester) async {
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pump();
      expect(editorOf(tester).root.nodes[0], isA<FractionNode>());
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.digit6,
        physicalKey: PhysicalKeyboardKey.digit6,
        character: '^',
      );
      await tester.pump();
      expect(debugOf(tester), contains('^'));
    });

    testWidgets('parentheses and postfix', (tester) async {
      await pumpKeys(tester);
      // Character-driven (as in a real layout with Shift).
      await tester.sendKeyEvent(LogicalKeyboardKey.digit9, character: '(');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0, character: ')');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: '!');
      await tester.pump();
      final nodes = editorOf(tester).root.nodes;
      expect(nodes[0], isA<ParenNode>());
      expect(nodes[1], isA<SymbolNode>());
      expect((nodes[1] as SymbolNode).kind, SymbolKind.factorial);
    });

    testWidgets('letters with function name conversion', (tester) async {
      await pumpKeys(tester);
      for (final key in [
        LogicalKeyboardKey.keyS,
        LogicalKeyboardKey.keyI,
        LogicalKeyboardKey.keyN,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await tester.pump();
      final nodes = editorOf(tester).root.nodes;
      expect(nodes.single, isA<FuncNode>());
      expect((nodes.single as FuncNode).function, const BuiltinRef('sin'));
    });

    testWidgets('pi becomes a symbol, unknown names stay', (tester) async {
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.pump();
      final nodes = editorOf(tester).root.nodes;
      expect(nodes.single, isA<SymbolNode>());
      expect((nodes.single as SymbolNode).kind, SymbolKind.pi);
      // New input: ab stays a letter sequence.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pump();
      expect(debugOf(tester), 'ab|');
    });

    testWidgets('Enter and = commit, Esc clears', (tester) async {
      await pumpKeys(tester);
      final container = containerOf(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.add,
        physicalKey: PhysicalKeyboardKey.numpadAdd,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 300));
      expect(container.read(historyProvider).entries, hasLength(1));
      expect(editorOf(tester).root.nodes, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pump(const Duration(milliseconds: 300));
      expect(container.read(historyProvider).entries, hasLength(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
      await tester.pump();
      expect(debugOf(tester), '4|');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(editorOf(tester).root.nodes, isEmpty);
    });

    testWidgets('Backspace and arrows', (tester) async {
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.pump();
      expect(debugOf(tester), '13|2');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(debugOf(tester), '1|2');
    });

    testWidgets('Ctrl+Z / Ctrl+Shift+Z are undo/redo', (tester) async {
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump();
      expect(debugOf(tester), '1|');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(editorOf(tester).root.nodes, isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(debugOf(tester), '1|');
    });

    testWidgets('Ctrl+C/V copy and paste linearly', (tester) async {
      mockClipboard();
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.add,
        physicalKey: PhysicalKeyboardKey.numpadAdd,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_clipboard, '1+2');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(editorOf(tester).root.nodes, isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(debugOf(tester), '1+2|');
    });

    testWidgets('a variable named like a function survives copy and paste', (
      tester,
    ) async {
      mockClipboard();
      await pumpKeys(tester);
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      // f·(x+1): the letter `f`, then a parenthesis (not the call f(x+1)).
      final product = MathRow([
        const CharNode('f'),
        ParenNode(
          content: MathRow(const [CharNode('x'), CharNode('+'), CharNode('1')]),
        ),
      ]);
      container
          .read(calculatorEditorProvider.notifier)
          .handleAction(InsertExpressionAction(product));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_clipboard, '(f)(x+1)');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(editorOf(tester).root.nodes, isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      final pasted = editorOf(tester).root;
      expect(pasted.nodes.whereType<FuncNode>(), isEmpty);
      expect(pasted.nodes.first, const CharNode('f'));
      expect(
        tokenizeRow(pasted).flatMap(Parser.parse),
        tokenizeRow(product).flatMap(Parser.parse),
      );
    });

    testWidgets('paste inserts at the cursor', (tester) async {
      mockClipboard();
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.add,
        physicalKey: PhysicalKeyboardKey.numpadAdd,
      );
      _clipboard = '5';
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(debugOf(tester), '1+5|');
    });

    testWidgets('copy takes the displayed result when the input is empty', (
      tester,
    ) async {
      mockClipboard();
      await pumpKeys(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.asterisk,
        physicalKey: PhysicalKeyboardKey.digit8,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_clipboard, '42');
    });

    testWidgets('Home, End, Delete and Ctrl+Y', (tester) async {
      await pumpKeys(tester);
      for (final key in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      expect(debugOf(tester), '|123');
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(debugOf(tester), '|23');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      expect(debugOf(tester), '23|');
      // Nothing to the right: Delete must not delete backwards.
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(debugOf(tester), '23|');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      // One undo step brings the deleted digit back.
      expect(debugOf(tester), '1|23');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      // Redo returns to the state the undo left (cursor at the end).
      expect(debugOf(tester), '23|');
      await tester.pump();
    });

    testWidgets('unmapped keys are left to the system', (tester) async {
      await pumpKeys(tester);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.f1), isFalse);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.tab), isFalse);
      expect(editorOf(tester).root.nodes, isEmpty);
    });

    testWidgets('keys reach the editor of an open sheet, Esc closes it', (
      tester,
    ) async {
      await pumpKeys(tester);
      final context = tester.element(find.byType(AppShell));
      final container = ProviderScope.containerOf(context);
      container.read(activeEditorsProvider).claim(EditorTarget.detail);
      unawaited(
        VxSheet.show<void>(
          context: context,
          builder: (_) => MathEditorView(
            key: const ValueKey('sheet-editor'),
            editorProvider: detailEditorProvider,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit2), isTrue);
      await tester.pump();
      expect(debugString(container.read(detailEditorProvider)), '2|');
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('sheet-editor')), findsNothing);
      expect(debugString(container.read(detailEditorProvider)), '2|');
    });

    testWidgets('keys follow the open editor through nested sheets and '
        'back', (tester) async {
      await pumpKeys(tester);
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('g', MathRow(const [CharNode('x')]));
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      String graph() => debugString(container.read(graphEditorProvider));
      String detail() => debugString(container.read(detailEditorProvider));

      await tester.tap(find.text('Graph').first);
      await settle();
      await tester.tap(find.text('Add function'));
      await settle();
      // Graph editor.
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit2), isTrue);
      expect(graph(), '2|');
      // Library list on top: no editor there, nothing behind it is typed
      // into.
      await tester.tap(find.text('ƒ'));
      await settle();
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit3), isFalse);
      expect(graph(), '2|');
      // Detail inside the library.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('lib:g')),
          matching: find.byKey(const ValueKey('icon:caretRight')),
        ),
      );
      await settle();
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit4), isTrue);
      expect(detail(), 'x4|');
      expect(graph(), '2|');
      // The "discard changes" dialog covers the detail.
      await tester.tap(
        find.descendant(
          of: find.byType(DefinitionDetail),
          matching: find.byKey(const ValueKey('icon:caretLeft')),
        ),
      );
      await settle();
      expect(find.text('Discard'), findsOneWidget);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit5), isFalse);
      expect(detail(), 'x4|');
      await tester.tap(find.text('Discard'));
      await settle();
      // Back in the list, then the library closes: graph editor again.
      expect(find.byType(DefinitionDetail), findsNothing);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit6), isFalse);
      await tester.tap(
        find.descendant(
          of: find.byType(LibrarySheet),
          matching: find.byKey(const ValueKey('icon:x')),
        ),
      );
      await settle();
      expect(find.byType(LibrarySheet), findsNothing);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit7), isTrue);
      expect(graph(), '27|');
      expect(detail(), 'x4|');
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
    });

    testWidgets('portrait phone: keys reach the graph editor in the function '
        'sheet and the fields of the custom range', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpKeys(tester);
      final container = containerOf(tester);
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await tester.tap(find.text('Graph').first);
      await settle();
      await tester.tap(find.text('Add function'));
      await settle();
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit2), isTrue);
      expect(debugString(container.read(graphEditorProvider)), '2|');
      // The custom range on top takes the keys …
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      await tester.tap(find.text('Custom range…'));
      await settle();
      final before = container.read(rangeFieldsProvider).fields.first;
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit3), isTrue);
      expect(container.read(rangeFieldsProvider).fields.first, '${before}3');
      expect(debugString(container.read(graphEditorProvider)), '2|');
      // … and hands them back when it closes.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle();
      expect(find.text('x min'), findsNothing);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit4), isTrue);
      expect(debugString(container.read(graphEditorProvider)), '24|');
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
    });

    testWidgets('keys go to the page that shows: the calculator while a '
        'graph edit stays open on the other page', (tester) async {
      await pumpKeys(tester);
      final container = containerOf(tester);
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await tester.tap(find.text('Graph').first);
      await settle();
      await tester.tap(find.text('Add function'));
      await settle();
      await tester.tap(find.text('Calculator').first);
      await settle();
      expect(container.read(graphEditProvider).name, 'f');
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit2), isTrue);
      expect(debugOf(tester), '2|');
      expect(container.read(graphEditorProvider).root.nodes, isEmpty);
      await tester.tap(find.text('Graph').first);
      await settle();
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit3), isTrue);
      expect(debugString(container.read(graphEditorProvider)), '3|');
      expect(debugOf(tester), '2|');
    });

    testWidgets('a sheet without an editor does not type into the calculator', (
      tester,
    ) async {
      await pumpKeys(tester);
      final context = tester.element(find.byType(AppShell));
      final container = ProviderScope.containerOf(context);
      unawaited(
        VxSheet.show<void>(
          context: context,
          builder: (_) => const SizedBox(key: ValueKey('plain-sheet')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.digit2), isFalse);
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('plain-sheet')), findsNothing);
    });
  });
}
