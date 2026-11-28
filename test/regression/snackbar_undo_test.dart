import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Snackbar undo must keep working after the widget that showed it has
/// been removed (the pill lives in the root overlay for several seconds).
void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('topBar:settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder inSettings(FinderBase<Element> matching) =>
      find.descendant(of: find.byType(SettingsPage), matching: matching);

  Future<void> tapSetting(WidgetTester tester, Finder target) async {
    final list = find.descendant(
      of: find.byType(SettingsPage),
      matching: find.byType(ListView),
    );
    for (var i = 0; i < 12 && target.evaluate().isEmpty; i++) {
      await tester.drag(list.first, const Offset(0, -300));
      await tester.pump();
    }
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
  }

  void addCalculation(ProviderContainer container) {
    container
        .read(historyProvider.notifier)
        .addEntry(
          kind: HistoryKind.calculation,
          input: MathRow(const [CharNode('1')]),
          result: RationalValue.fromInt(1),
          angleMode: AngleMode.deg,
        );
  }

  testWidgets('clear history, close the settings, then undo', (tester) async {
    await pumpApp(tester);
    final container = containerOf(tester);
    addCalculation(container);
    await openSettings(tester);
    await tapSetting(tester, inSettings(find.text('Clear history')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(container.read(historyProvider).entries, isEmpty);
    await tester.tap(inSettings(find.byKey(const ValueKey('icon:x'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SettingsPage), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(container.read(historyProvider).entries, hasLength(1));
  });

  testWidgets('clear history, open About, then undo', (tester) async {
    await pumpApp(tester);
    final container = containerOf(tester);
    addCalculation(container);
    await openSettings(tester);
    await tapSetting(tester, inSettings(find.text('Clear history')));
    await tester.pump(const Duration(milliseconds: 200));
    await tapSetting(tester, inSettings(find.text('About Vertex')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(container.read(historyProvider).entries, hasLength(1));
  });

  testWidgets('delete in the library, close the sheet, then undo', (
    tester,
  ) async {
    await pumpApp(tester);
    final container = containerOf(tester);
    container
        .read(workspaceProvider.notifier)
        .defineFunction('f', MathRow(const [CharNode('x')]));
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.fling(
      find.byKey(const ValueKey('lib:f')),
      const Offset(-500, 0),
      800,
    );
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(container.read(workspaceProvider).functions, isEmpty);
    await tester.tap(
      find.descendant(
        of: find.byType(LibrarySheet),
        matching: find.byKey(const ValueKey('icon:x')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LibrarySheet), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(container.read(workspaceProvider).functions.keys, contains('f'));
  });

  testWidgets('overwrite by commit, switch the area, then undo', (
    tester,
  ) async {
    await pumpApp(tester);
    final container = containerOf(tester);
    container
        .read(workspaceProvider.notifier)
        .defineVariable(
          'a',
          MathRow(const [CharNode('3')]),
          RationalValue.fromInt(3),
        );
    final editor = container.read(calculatorEditorProvider.notifier);
    editor.handleAction(const InsertCharAction('5'));
    editor.handleAction(const StoreAsAction('a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container.read(workspaceProvider).variables['a']!.value,
      RationalValue.fromInt(5),
    );
    container.read(activeAreaProvider.notifier).showGraph();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(
      container.read(workspaceProvider).variables['a']!.value,
      RationalValue.fromInt(3),
    );
  });
}
