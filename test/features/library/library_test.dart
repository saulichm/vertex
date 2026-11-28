import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/library/definition_detail.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  const locale = Locale('en');

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: locale)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> openLibrary(WidgetTester tester) async {
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder detailKey(String id) => find.descendant(
    of: find.byType(DefinitionDetail),
    matching: find.byKey(ValueKey('key:$id')),
  );

  Future<void> tapDetailKey(WidgetTester tester, String id) async {
    await tester.tap(detailKey(id));
    await tester.pump();
  }

  Future<void> tapDetailTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(DefinitionDetail),
        matching: find.text(label),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void defineFunction(
    WidgetTester tester,
    String name,
    MathRow body, {
    bool visible = true,
  }) {
    containerOf(tester)
        .read(workspaceProvider.notifier)
        .defineFunction(name, body);
    if (!visible) {
      containerOf(tester).read(workspaceProvider.notifier).toggleVisible(name);
    }
  }

  group('library list', () {
    testWidgets('ƒ opens the sheet with functions and variables', (
      tester,
    ) async {
      await pumpApp(tester);
      containerOf(tester)
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('5')]),
            RationalValue.fromInt(5),
            now: DateTime.utc(2026, 5, 1, 10, 30),
          );
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Functions'), findsOneWidget);
      expect(find.text('Variables'), findsOneWidget);
      expect(find.byKey(const ValueKey('lib:f')), findsOneWidget);
      await tester.tap(find.text('Variables'));
      await tester.pump();
      expect(find.byKey(const ValueKey('lib:a')), findsOneWidget);
      // Value and time of change.
      expect(
        find.descendant(
          of: find.byType(LibrarySheet),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Updated'), findsOneWidget);
    });

    testWidgets('tap inserts and closes', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('lib:f')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Library'), findsNothing);
      final root = containerOf(tester).read(calculatorEditorProvider).root;
      expect(root.nodes.single, isA<FuncNode>());
    });

    testWidgets('eye toggles visibility', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      final container = containerOf(tester);
      expect(container.read(workspaceProvider).functions['f']!.visible, isTrue);
      await tester.tap(find.byKey(const ValueKey('icon:eye')));
      await tester.pump();
      expect(
        container.read(workspaceProvider).functions['f']!.visible,
        isFalse,
      );
    });

    testWidgets('swipe deletes with undo', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.fling(
        find.byKey(const ValueKey('lib:f')),
        const Offset(-500, 0),
        800,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      final container = containerOf(tester);
      expect(container.read(workspaceProvider).functions, isEmpty);
      expect(find.text('Deleted “f(x)”'), findsOneWidget);
      // Pump the snackbar entrance (160 ms) to the end, otherwise the tap misses.
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(container.read(workspaceProvider).functions.keys, contains('f'));
    });

    testWidgets('a missing name shows the error state', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('b')]));
      await openLibrary(tester);
      expect(find.text('“b” is not defined'), findsOneWidget);
    });
  });

  group('empty library', () {
    Finder newFunctionRow() => find
        .ancestor(
          of: find.descendant(
            of: find.byType(LibrarySheet),
            matching: find.text('New function'),
          ),
          matching: find.byType(Row),
        )
        .first;

    testWidgets('"New function" is centered below the centered text', (
      tester,
    ) async {
      await pumpApp(tester);
      await openLibrary(tester);
      final text = tester.getRect(find.text('No functions defined yet.'));
      final row = tester.getRect(newFunctionRow());
      // Icon and label together, not a row that spans the sheet.
      final icon = tester.getRect(
        find.descendant(
          of: newFunctionRow(),
          matching: find.byKey(const ValueKey('icon:plus')),
        ),
      );
      final label = tester.getRect(find.text('New function'));
      expect(
        (icon.left + label.right) / 2,
        moreOrLessEquals(text.center.dx, epsilon: 1),
      );
      expect(row.top, greaterThan(text.bottom));
    });

    testWidgets('with functions "New function" is a row at the left', (
      tester,
    ) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      final sheet = tester.getRect(find.byType(LibrarySheet));
      final row = tester.getRect(newFunctionRow());
      expect(row.left, lessThan(sheet.left + 40));
      expect(row.right, greaterThan(sheet.right - 40));
    });
  });

  group('library detail', () {
    testWidgets('edit and save a function', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      expect(find.byType(DefinitionDetail), findsOneWidget);
      // Body `x` → `x+1`: to the end, +1.
      await tapDetailKey(tester, 'right');
      await tapDetailKey(tester, 'plus');
      await tapDetailKey(tester, 'd1');
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      expect(find.byType(DefinitionDetail), findsNothing);
      final body = containerOf(tester)
          .read(workspaceProvider)
          .functions['f']!
          .body;
      expect(body.nodes.length, 3);
    });

    testWidgets('Android back leads from the detail to the list', (
      tester,
    ) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      expect(find.byType(DefinitionDetail), findsOneWidget);
      // ignore: invalid_use_of_protected_member
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(DefinitionDetail), findsNothing);
      expect(find.text('Library'), findsOneWidget);
    });

    testWidgets('inserting from the graph switches to the calculator', (
      tester,
    ) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      containerOf(tester).read(activeAreaProvider.notifier).showGraph();
      await tester.pump(const Duration(milliseconds: 300));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('lib:f')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(containerOf(tester).read(activeAreaProvider), AppArea.calculator);
    });

    testWidgets('an unknown name saves, the list shows the error state', (
      tester,
    ) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      // Clear everything, type `b` (undefined, late binding allowed).
      await tapDetailKey(tester, 'clear');
      containerOf(tester)
          .read(detailEditorProvider.notifier)
          .handleAction(const InsertCharAction('b'));
      await tester.pump();
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      // Saved, detail closed, error state in the list.
      expect(find.byType(DefinitionDetail), findsNothing);
      expect(find.text('“b” is not defined'), findsOneWidget);
      final body = containerOf(tester)
          .read(workspaceProvider)
          .functions['f']!
          .body;
      expect(body.nodes.single, const CharNode('b'));
    });

    testWidgets('an empty body shows an error, no saving', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      await tapDetailKey(tester, 'clear');
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      expect(find.text('Incomplete expression'), findsOneWidget);
      expect(find.byType(DefinitionDetail), findsOneWidget);
      final body = containerOf(tester)
          .read(workspaceProvider)
          .functions['f']!
          .body;
      expect(body.nodes.single, const CharNode('x'));
    });

    testWidgets('a cycle is rejected', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      defineFunction(tester, 'g', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      // f := g(x).
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      await tapDetailKey(tester, 'clear');
      await tapDetailTab(tester, 'More');
      await tapDetailKey(tester, 'funcg');
      await tapDetailTab(tester, 'Basic');
      await tapDetailKey(tester, 'x');
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      expect(find.byType(DefinitionDetail), findsNothing);
      // g := f(x) → circular.
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).at(1));
      await tester.pump();
      await tapDetailKey(tester, 'clear');
      await tapDetailTab(tester, 'More');
      await tapDetailKey(tester, 'funcf');
      await tapDetailTab(tester, 'Basic');
      await tapDetailKey(tester, 'x');
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      expect(find.textContaining('Circular definition'), findsOneWidget);
      expect(find.byType(DefinitionDetail), findsOneWidget);
    });

    testWidgets('create a new function', (tester) async {
      await pumpApp(tester);
      await openLibrary(tester);
      expect(find.text('No functions defined yet.'), findsOneWidget);
      await tester.tap(find.text('New function').first);
      await tester.pump();
      expect(find.byType(DefinitionDetail), findsOneWidget);
      await tapDetailKey(tester, 'x');
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      expect(find.byType(DefinitionDetail), findsNothing);
      final container = containerOf(tester);
      expect(container.read(workspaceProvider).functions.keys, contains('f'));
      expect(find.byKey(const ValueKey('lib:f')), findsOneWidget);
    });

    testWidgets('editing a variable re-evaluates', (tester) async {
      await pumpApp(tester);
      containerOf(tester)
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('5')]),
            RationalValue.fromInt(5),
          );
      await openLibrary(tester);
      await tester.tap(find.text('Variables'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      await tapDetailKey(tester, 'right');
      await tapDetailKey(tester, 'plus');
      await tapDetailKey(tester, 'd1');
      await tapDetailKey(tester, 'equals');
      await tester.pump();
      expect(
        containerOf(tester).read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(6),
      );
    });

    testWidgets('delete in the detail with undo', (tester) async {
      await pumpApp(tester);
      defineFunction(tester, 'f', MathRow(const [CharNode('x')]));
      await openLibrary(tester);
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('icon:trash')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(DefinitionDetail), findsNothing);
      expect(find.text('Deleted “f(x)”'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(
        containerOf(tester).read(workspaceProvider).functions.keys,
        contains('f'),
      );
    });
  });
}
