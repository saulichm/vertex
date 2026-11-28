import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

void main() {
  Future<void> pumpEditor(WidgetTester tester, {double width = 300}) =>
      pumpVxFrame(
        tester,
        Center(
          child: SizedBox(width: width, child: const MathEditorView()),
        ),
      );

  EditorNotifier editorOf(WidgetTester tester) =>
      containerOf(tester).read(calculatorEditorProvider.notifier);

  EditorState stateOf(WidgetTester tester) =>
      containerOf(tester).read(calculatorEditorProvider);

  void type(WidgetTester tester, String chars) {
    final editor = editorOf(tester);
    for (final c in chars.runes.map(String.fromCharCode)) {
      editor.handleAction(InsertCharAction(c));
    }
  }

  MathView mathOf(WidgetTester tester) =>
      tester.widget<MathView>(find.byType(MathView).first);

  group('rendering', () {
    testWidgets('an empty input shows the caret at the start', (tester) async {
      await pumpEditor(tester);
      final math = mathOf(tester);
      expect(math.cursor, Cursor(EditorPath(), 0));
      expect(math.showCaret, isTrue);
    });

    testWidgets('the input renders with the caret behind it', (tester) async {
      await pumpEditor(tester);
      type(tester, '12');
      await tester.pump();
      final math = mathOf(tester);
      expect(math.cursor, Cursor(EditorPath(), 2));
      expect(math.showCaret, isTrue);
    });

    testWidgets('the active slot follows the cursor', (tester) async {
      await pumpEditor(tester);
      editorOf(tester).handleAction(const FractionAction());
      await tester.pump();
      expect(mathOf(tester).activeSlot, stateOf(tester).cursor.row);
    });
  });

  group('marked structure', () {
    testWidgets('⌫ at the start of a filled fraction shows the mark', (
      tester,
    ) async {
      await pumpEditor(tester);
      final editor = editorOf(tester);
      type(tester, '1');
      editor.handleAction(const FractionAction());
      type(tester, '2');
      for (var i = 0; i < 3; i++) {
        editor.handleAction(const MoveLeftAction());
      }
      editor.handleAction(const BackspaceAction());
      await tester.pump();
      expect(stateOf(tester).markedStructure, isNotNull);
      expect(mathOf(tester).markedStructure, stateOf(tester).markedStructure);
    });
  });

  group('tap', () {
    testWidgets('a tap on the left sets the cursor to the start', (
      tester,
    ) async {
      await pumpEditor(tester);
      type(tester, '12');
      await tester.pump();
      final topLeft = tester.getTopLeft(find.byType(MathView).first);
      await tester.tapAt(topLeft + const Offset(2, 10));
      await tester.pump();
      expect(stateOf(tester).cursor, Cursor(EditorPath(), 0));
    });

    testWidgets('a tap on the right sets the cursor to the end', (
      tester,
    ) async {
      await pumpEditor(tester);
      type(tester, '12');
      await tester.pump();
      editorOf(tester).handleAction(const MoveLeftAction());
      editorOf(tester).handleAction(const MoveLeftAction());
      await tester.pump();
      final topRight = tester.getTopRight(find.byType(MathView).first);
      await tester.tapAt(topRight + const Offset(-2, 10));
      await tester.pump();
      expect(stateOf(tester).cursor, Cursor(EditorPath(), 2));
    });
  });

  group('drag', () {
    testWidgets('a horizontal drag moves step by step', (tester) async {
      await pumpEditor(tester);
      type(tester, '12');
      await tester.pump();
      editorOf(tester).handleAction(const MoveLeftAction());
      editorOf(tester).handleAction(const MoveLeftAction());
      await tester.pump();
      expect(stateOf(tester).cursor.index, 0);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(MathView).first),
      );
      // Start (slop) + 10 × 5 dp = 2 steps of 14 dp (the rest remains).
      await gesture.moveBy(const Offset(20, 0));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(5, 0));
      }
      await tester.pump();
      expect(stateOf(tester).cursor.index, 2);
      // Back: −50 dp = 3 steps, the cursor clamps at 0.
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-5, 0));
      }
      await tester.pump();
      expect(stateOf(tester).cursor.index, 0);
      await gesture.up();
      await tester.pump();
    });

    testWidgets('the magnifier appears while dragging and goes afterwards', (
      tester,
    ) async {
      await pumpEditor(tester);
      type(tester, '12');
      await tester.pump();
      expect(find.byType(CursorMagnifier), findsNothing);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(MathView).first),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(find.byType(CursorMagnifier), findsOneWidget);
      await gesture.up();
      await tester.pump();
      expect(find.byType(CursorMagnifier), findsNothing);
    });
  });

  group('drag and type', () {
    testWidgets('typing during a caret drag does not throw', (tester) async {
      await pumpEditor(tester);
      type(tester, '12345');
      await tester.pump();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(MathView).first),
      );
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(find.byType(CursorMagnifier), findsOneWidget);
      type(tester, '6');
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pump();
      expect(find.byType(CursorMagnifier), findsOneWidget);
      await gesture.up();
      await tester.pump();
    });
  });

  group('blinking', () {
    testWidgets('the caret blinks after 500 ms of inactivity', (tester) async {
      await pumpEditor(tester);
      expect(mathOf(tester).showCaret, isTrue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(mathOf(tester).showCaret, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(mathOf(tester).showCaret, isFalse);
      await tester.pump(const Duration(milliseconds: 500));
      expect(mathOf(tester).showCaret, isTrue);
    });

    testWidgets('input restarts the grace period', (tester) async {
      await pumpEditor(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(mathOf(tester).showCaret, isFalse);
      type(tester, '1');
      await tester.pump();
      expect(mathOf(tester).showCaret, isTrue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(mathOf(tester).showCaret, isTrue);
    });
  });

  group('scrolling', () {
    testWidgets('the caret stays visible (long input)', (tester) async {
      await pumpEditor(tester, width: 200);
      type(tester, ''.padLeft(30, '1'));
      await tester.pump();
      await tester.pump();
      final pixels = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .pixels;
      expect(pixels, greaterThan(0));
    });

    testWidgets('cursor to the start scrolls back', (tester) async {
      await pumpEditor(tester, width: 200);
      type(tester, ''.padLeft(30, '1'));
      await tester.pump();
      await tester.pump();
      editorOf(tester).handleAction(SetCursorAction(Cursor(EditorPath(), 0)));
      await tester.pump();
      await tester.pump();
      expect(stateOf(tester).cursor.index, 0);
      final pixels = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .pixels;
      expect(pixels, 0);
    });
  });

  group('scrolling (clamped)', () {
    ScrollPosition positionOf(WidgetTester tester) =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position;

    testWidgets('typing at the end never leaves the scroll range', (
      tester,
    ) async {
      await pumpEditor(tester, width: 200);
      type(tester, ''.padLeft(30, '1'));
      await tester.pump();
      await tester.pump();
      type(tester, '1');
      await tester.pump();
      final position = positionOf(tester);
      expect(position.pixels, position.maxScrollExtent);
      expect(position.activity, isA<IdleScrollActivity>());
    });

    testWidgets('the caret at the end of a long row is fully visible', (
      tester,
    ) async {
      await pumpEditor(tester, width: 200);
      type(tester, ''.padLeft(30, '1'));
      await tester.pump();
      await tester.pump();
      final render = tester.renderObject<MathRenderObject>(
        find.byType(MathView).first,
      );
      final caret = caretRect(render.currentLayout!, stateOf(tester).cursor);
      final viewport = tester.getRect(find.byType(Scrollable));
      final right = render.localToGlobal(caret.topRight).dx;
      // Half a caret of room beyond the row edge is not clipped.
      expect(right, lessThanOrEqualTo(viewport.right + 1));
      expect(find.byType(ClipRect), findsWidgets);
    });

    testWidgets('a view that mounts with a long row shows the caret', (
      tester,
    ) async {
      await pumpEditor(tester, width: 200);
      type(tester, ''.padLeft(30, '1'));
      await tester.pump();
      // Unmount and mount again, as the calculator does around `=`.
      await pumpVxFrame(tester, const SizedBox());
      await pumpEditor(tester, width: 200);
      await tester.pump();
      final position = positionOf(tester);
      expect(position.pixels, position.maxScrollExtent);
      expect(position.pixels, greaterThan(0));
    });
  });

  group('shake', () {
    Finder shaken() => find.byWidgetPredicate(
      (w) => w is Transform && w.transform.getTranslation().x != 0,
    );

    testWidgets('a failed commit shakes the row', (tester) async {
      await pumpEditor(tester);
      type(tester, '1+');
      await tester.pump();
      editorOf(tester).handleAction(const CommitAction());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(shaken(), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(shaken(), findsNothing);
    });
  });
}
