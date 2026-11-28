import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';

import '../test_harness.dart';

MathView editorMathView(WidgetTester tester) =>
    tester.widget<MathView>(find.byType(MathView));

Future<void> pumpEditor(WidgetTester tester, {bool reduced = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: reduced
            ? (context, routeChild) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: routeChild!,
              )
            : null,
        home: const Scaffold(body: MathEditorView()),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('insert animation', () {
    testWidgets('fraction slot scales 0.8 → 1', (tester) async {
      await pumpEditor(tester);
      final container = containerOf(tester);
      container
          .read(calculatorEditorProvider.notifier)
          .handleAction(const FractionAction());
      await tester.pump();
      var view = editorMathView(tester);
      expect(view.freshSlot, isNotNull);
      expect(view.freshScale, moreOrLessEquals(0.8));
      await tester.pump(const Duration(milliseconds: 45));
      view = editorMathView(tester);
      expect(view.freshScale, greaterThan(0.8));
      expect(view.freshScale, lessThan(1.0));
      await tester.pump(const Duration(milliseconds: 100));
      view = editorMathView(tester);
      expect(view.freshSlot, isNull);
      expect(view.freshScale, 1);
    });

    testWidgets('typing into the slot ends the animation', (tester) async {
      await pumpEditor(tester);
      final container = containerOf(tester);
      final editor = container.read(calculatorEditorProvider.notifier);
      editor.handleAction(const FractionAction());
      await tester.pump();
      expect(editorMathView(tester).freshSlot, isNotNull);
      editor.handleAction(const InsertCharAction('1'));
      await tester.pump();
      final view = editorMathView(tester);
      expect(view.freshSlot, isNull);
      expect(view.freshScale, 1);
    });

    testWidgets('a digit does not trigger an animation', (tester) async {
      await pumpEditor(tester);
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .handleAction(const InsertCharAction('1'));
      await tester.pump();
      final view = editorMathView(tester);
      expect(view.freshSlot, isNull);
      expect(view.freshScale, 1);
    });

    testWidgets('reduced motion does not animate', (tester) async {
      await pumpEditor(tester, reduced: true);
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .handleAction(const FractionAction());
      await tester.pump();
      final view = editorMathView(tester);
      expect(view.freshSlot, isNull);
      expect(view.freshScale, 1);
    });

    test('the pulse only counts structure insertions', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final editor = container.read(calculatorEditorProvider.notifier);
      expect(editor.insertPulse, 0);
      editor.handleAction(const InsertCharAction('1'));
      expect(editor.insertPulse, 0);
      editor.handleAction(const FractionAction());
      expect(editor.insertPulse, 1);
      // Prefilled (x² template), cursor outside → no new slot.
      editor.handleAction(const SquareAction());
      expect(editor.insertPulse, 1);
      editor.handleAction(const PowerAction());
      expect(editor.insertPulse, 2);
    });
  });
}
