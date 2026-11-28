import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/widgets/vx_dialog.dart';
import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/features/library/definition_detail.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/state/definitions.dart';
import 'package:vertex/state/editor_events.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart' show pumpVx;

void main() {
  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
  }

  void commit(ProviderContainer container, String digits) {
    final editor = container.read(calculatorEditorProvider.notifier);
    for (final c in digits.split('')) {
      editor.handleAction(InsertCharAction(c));
    }
    editor.handleAction(const CommitAction());
  }

  Finder inSettings(FinderBase<Element> matching) =>
      find.descendant(of: find.byType(SettingsPage), matching: matching);

  Future<void> tapSetting(WidgetTester tester, String label) async {
    final target = inSettings(find.text(label));
    final list = inSettings(find.byType(ListView));
    for (var i = 0; i < 12 && target.evaluate().isEmpty; i++) {
      await tester.drag(list.first, const Offset(0, -300));
      await tester.pump();
    }
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
  }

  testWidgets('"New function" never reuses a name that is taken', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    final workspace = container.read(workspaceProvider.notifier);
    for (final name in allowedDefinitionNames) {
      workspace.defineFunction(name, MathRow(const [CharNode('x')]));
    }
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final list = find.descendant(
      of: find.byType(LibrarySheet),
      matching: find.byType(ListView),
    );
    await tester.drag(list, const Offset(0, -5000));
    await tester.pump();
    await tester.tap(find.text('New function'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DefinitionDetail), findsNothing);
    expect(find.textContaining('All names are in use'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  // The sheet covers the display, so the calculation shown there is
  // listed (beside the keypad, in landscape, it is left out).
  testWidgets('the history sheet lists the calculation that is on display', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    commit(container, '5');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('Show history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final entry = container.read(historyProvider).entries.single;
    expect(
      find.descendant(
        of: find.byType(HistoryStream),
        matching: find.byKey(ValueKey('entry:${entry.id}')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('example:0')), findsNothing);
  });

  testWidgets('an empty history shows the examples', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.textContaining('Show history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('example:0')), findsOneWidget);
  });

  testWidgets('clear history removes the displayed calculation, undo '
      'brings it back', (tester) async {
    final container = await pumpApp(tester);
    commit(container, '5');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(currentCalcProvider), isNotNull);
    await tester.tap(find.byKey(const ValueKey('topBar:settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tapSetting(tester, 'Clear history');
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(currentCalcProvider), isNull);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(container.read(historyProvider).entries, hasLength(1));
    expect(container.read(currentCalcProvider), isNotNull);
  });

  testWidgets('reset all data also clears input and undo', (tester) async {
    final container = await pumpApp(tester);
    commit(container, '5');
    final editor = container.read(calculatorEditorProvider.notifier);
    editor.handleAction(const InsertCharAction('7'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('topBar:settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tapSetting(tester, 'Reset all data');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(calculatorEditorProvider).root.isEmpty, isTrue);
    expect(container.read(currentCalcProvider), isNull);
    container.read(calculatorEditorProvider.notifier).undo();
    expect(
      container.read(calculatorEditorProvider).root.isEmpty,
      isTrue,
      reason: 'no undo back to the old input',
    );
  });

  testWidgets('a slow drag on the grip collapses the keypad', (tester) async {
    await pumpApp(tester);
    final before = tester.getSize(find.byType(VertexKeypad).first).height;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('grip'))),
    );
    for (var i = 0; i < 30; i++) {
      await gesture.moveBy(const Offset(0, 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSize(find.byType(VertexKeypad).first).height,
      lessThan(before / 2),
    );
  });

  testWidgets('the confirmation dialog scrolls instead of overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpVx(tester, const SizedBox());
    VxDialog.confirm(
      context: tester.element(find.byType(Scaffold)),
      title: 'Reset all data?',
      message:
          'History, variables, functions and settings will be permanently '
              'deleted. ' *
          3,
      cancelLabel: 'Cancel',
      confirmLabel: 'Reset',
      destructive: true,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
