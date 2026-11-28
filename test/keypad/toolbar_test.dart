import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/key_toolbar.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/keypad/letter_picker_state.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';

import '../test_harness.dart';

void main() {
  DeckPage page = DeckPage.std;
  DeckPage? selected;

  Future<void> pumpToolbar(
    WidgetTester tester, {
    Locale? locale,
    bool showTabs = true,
  }) async {
    page = DeckPage.std;
    selected = null;
    await pumpVx(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SizedBox(
          height: 44,
          child: KeyToolbar(
            page: page,
            showTabs: showTabs,
            onPage: (p) {
              selected = p;
              setState(() => page = p);
            },
          ),
        ),
      ),
      locale: locale,
    );
  }

  Finder activeUnderline() => find.byWidgetPredicate(
    (w) =>
        w is AnimatedContainer &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).color != Colors.transparent,
  );

  group('tabs', () {
    testWidgets('show labels', (tester) async {
      await pumpToolbar(tester, locale: const Locale('en'));
      expect(find.text('Basic'), findsOneWidget);
      expect(find.text('Bases'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
    });

    testWidgets('show English labels', (tester) async {
      await pumpToolbar(tester, locale: const Locale('en'));
      expect(find.text('Basic'), findsOneWidget);
      expect(find.text('Bases'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
    });

    testWidgets('a tap reports the page, the underline moves', (tester) async {
      await pumpToolbar(tester);
      expect(activeUnderline(), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab:more')));
      await tester.pumpAndSettle();
      expect(selected, DeckPage.more);
      expect(activeUnderline(), findsOneWidget);
    });

    testWidgets('without tabs: cursor and undo stay', (tester) async {
      await pumpToolbar(tester, showTabs: false);
      expect(find.text('Basic'), findsNothing);
      expect(find.text('◀'), findsOneWidget);
      expect(find.text('▶'), findsOneWidget);
      expect(find.text('↶'), findsOneWidget);
    });
  });

  group('tap targets and picker title', () {
    testWidgets('toolbar keys react on at least 44 dp', (tester) async {
      tester.view.physicalSize = const Size(360, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await pumpToolbar(tester);
      Size hit(Finder key) => tester.getSize(
        find.descendant(of: key, matching: find.byType(Listener)).first,
      );
      for (final id in ['key:shift', 'key:left', 'key:right']) {
        final size = hit(find.byKey(ValueKey(id)));
        expect(size.width, greaterThanOrEqualTo(44), reason: id);
        expect(size.height, greaterThanOrEqualTo(44), reason: id);
      }
      for (final id in ['tab:std', 'tab:sys', 'tab:more']) {
        final size = hit(find.byKey(ValueKey(id)));
        expect(size.height, greaterThanOrEqualTo(44), reason: id);
        expect(size.width, greaterThanOrEqualTo(40), reason: id);
      }
      final undo = tester.getSize(
        find
            .ancestor(of: find.text('↶'), matching: find.byType(Listener))
            .first,
      );
      expect(undo.width, greaterThanOrEqualTo(44));
    });

    testWidgets('an open picker shows its mode instead of the tabs', (
      tester,
    ) async {
      await pumpToolbar(tester);
      final container = containerOf(tester);
      container
          .read(letterPickerProvider.notifier)
          .open(LetterPickerMode.store);
      await tester.pump();
      expect(find.text('Store in'), findsOneWidget);
      expect(find.text('Basic'), findsNothing);
      container
          .read(letterPickerProvider.notifier)
          .open(LetterPickerMode.insert);
      await tester.pump();
      expect(find.text('Recall'), findsOneWidget);
      container.read(letterPickerProvider.notifier).close();
      await tester.pump();
      expect(find.text('Basic'), findsOneWidget);
    });
  });

  group('cursor and undo', () {
    testWidgets('◀ ▶ move the cursor', (tester) async {
      await pumpToolbar(tester);
      final editor = containerOf(tester)
          .read(calculatorEditorProvider.notifier);
      editor.handleAction(const InsertCharAction('1'));
      editor.handleAction(const InsertCharAction('2'));
      await tester.tap(find.text('◀'));
      await tester.pump();
      expect(
        containerOf(tester).read(calculatorEditorProvider).cursor.index,
        1,
      );
      await tester.tap(find.text('▶'));
      await tester.pump();
      expect(
        containerOf(tester).read(calculatorEditorProvider).cursor.index,
        2,
      );
    });

    testWidgets('tap = undo, hold = redo', (tester) async {
      await pumpToolbar(tester);
      final editor = containerOf(tester)
          .read(calculatorEditorProvider.notifier);
      editor.handleAction(const InsertCharAction('1'));
      editor.handleAction(const InsertCharAction('2'));

      await tester.tap(find.text('↶'));
      await tester.pump();
      expect(containerOf(tester).read(calculatorEditorProvider).root.length, 1);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('↶')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(containerOf(tester).read(calculatorEditorProvider).root.length, 2);
      await gesture.up();
      await tester.pump();
      // Releasing after redo does not trigger an additional undo.
      expect(containerOf(tester).read(calculatorEditorProvider).root.length, 2);
    });
  });
}
