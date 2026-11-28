import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/graph/function_list_sheet.dart';
import 'package:vertex/features/graph/function_panel.dart';
import 'package:vertex/features/graph/graph_page.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/features/shared/error_messages.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/definitions.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/numeric_fields.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

Future<void> pumpGraph(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(child: VertexApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text('Graph').first);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Point on the visible canvas (above the sheet).
Offset canvasPoint(WidgetTester tester) {
  final page = tester.getRect(find.byType(GraphPage));
  return Offset(page.center.dx, page.top + 60);
}

/// Drives spring animations (one `pump` = one frame, springs need
/// several).
Future<void> pumpFrames(WidgetTester tester, {int n = 20}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

void defineFn(
  WidgetTester tester,
  String name,
  MathRow body, {
  bool visible = true,
}) {
  final container = containerOf(tester);
  container.read(workspaceProvider.notifier).defineFunction(name, body);
  if (!visible) {
    container.read(workspaceProvider.notifier).toggleVisible(name);
  }
}

void main() {
  group('graph page', () {
    testWidgets('shows controls and the function list', (tester) async {
      await pumpGraph(tester);
      expect(find.byKey(const ValueKey('icon:home')), findsOneWidget);
      expect(find.byKey(const ValueKey('icon:more')), findsOneWidget);
      expect(find.text('Add function'), findsOneWidget);
    });

    testWidgets('an empty list shows a hint', (tester) async {
      await pumpGraph(tester);
      final l10n = AppLocalizations.of(tester.element(find.byType(GraphPage)));
      expect(find.text(l10n.graphEmptyList), findsOneWidget);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      expect(find.text(l10n.graphEmptyList), findsNothing);
    });

    testWidgets('pan commits the viewport (persisted)', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      await tester.dragFrom(canvasPoint(tester), const Offset(100, 0));
      await tester.pump(const Duration(milliseconds: 500));
      final viewport = container.read(graphViewportProvider);
      expect(viewport, isNotNull);
      expect(viewport!.centerX, lessThan(0));
      expect(container.read(settingsProvider).graph.lastViewport, viewport);
    });

    testWidgets('double tap zooms ×2', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      final point = canvasPoint(tester);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(point);
      await pumpFrames(tester, n: 10);
      final viewport = container.read(graphViewportProvider);
      expect(viewport, isNotNull);
      final size = container.read(graphCanvasSizeProvider);
      final standard = GraphViewport.standard(size.width).unitsPerPxX;
      expect(viewport!.unitsPerPxX, moreOrLessEquals(standard / 2));
      expect(viewport.unitsPerPxY, moreOrLessEquals(standard / 2));
    });

    testWidgets('⌂ resets the view', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      await tester.dragFrom(canvasPoint(tester), const Offset(100, 0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(graphViewportProvider), isNotNull);
      await tester.tap(find.byKey(const ValueKey('icon:home')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(graphViewportProvider), isNull);
    });

    testWidgets('⋯ menu toggles grid and labels', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      expect(find.text('Fit all functions'), findsOneWidget);
      expect(find.text('Grid'), findsOneWidget);
      expect(find.text('Axis labels'), findsOneWidget);
      expect(find.text('Custom range…'), findsOneWidget);
      await tester.tap(find.text('Grid'));
      await tester.pump();
      expect(container.read(settingsProvider).graph.showGrid, isFalse);
      await tester.tap(find.text('Axis labels'));
      await tester.pump();
      expect(container.read(settingsProvider).graph.showLabels, isFalse);
    });

    testWidgets('fit all frames the POIs', (tester) async {
      await pumpGraph(tester);
      defineFn(
        tester,
        'f',
        MathRow([
          const CharNode('x'),
          SupNode(exponent: rowOf('2')),
          const CharNode('−'),
          const CharNode('2'),
        ]),
      );
      await tester.pump();
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      await tester.tap(find.text('Fit all functions'));
      // The isolate runs in real time (the fake zone pauses), then drain.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1000)),
      );
      await tester.pump();
      await pumpFrames(tester, n: 10);
      final viewport = container.read(graphViewportProvider);
      expect(viewport, isNotNull);
      final size = container.read(graphCanvasSizeProvider);
      final view = PlotViewport.fromGraph(viewport!, size);
      // x: [−√2, √2] + 20 % per side.
      expect(view.xMin, moreOrLessEquals(-1.41421356 * 1.4, epsilon: 0.01));
      expect(view.xMax, moreOrLessEquals(1.41421356 * 1.4, epsilon: 0.01));
      expect(view.yMin, lessThan(-2));
    });

    testWidgets('custom range: validate and apply', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      await tester.tap(find.text('Custom range…'));
      await pumpFrames(tester, n: 10);
      expect(find.text('x min'), findsOneWidget);
      expect(find.text('−10'), findsWidgets);
      // Invalid: clear the x minimum → message, the sheet stays open.
      await tester.tap(find.text('x min'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('key:clear')));
      await tester.pump();
      await tester.tap(find.text('✓'));
      await tester.pump();
      expect(find.text('Min must be less than max'), findsOneWidget);
      expect(find.text('x min'), findsOneWidget);
      // Valid: 5 < 10 → apply and close.
      await tester.tap(find.byKey(const ValueKey('key:d5')));
      await tester.pump();
      await tester.tap(find.text('✓'));
      await pumpFrames(tester, n: 10);
      expect(find.text('x min'), findsNothing);
      final viewport = container.read(graphViewportProvider);
      expect(viewport, isNotNull);
      final size = container.read(graphCanvasSizeProvider);
      final view = PlotViewport.fromGraph(viewport!, size);
      expect(view.xMin, moreOrLessEquals(5));
      expect(view.xMax, moreOrLessEquals(10));
    });
  });

  group('custom range and the sheet', () {
    testWidgets('fields show the part above the sheet, apply maps onto it', (
      tester,
    ) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      await tester.tap(find.text('Custom range…'));
      await pumpFrames(tester, n: 10);
      // Standard view: the origin is centered above the sheet, so the
      // visible y range is symmetric.
      final fields = container.read(rangeFieldsProvider).fields;
      expect(fields[2], '-${fields[3]}');
      // Apply unchanged: the viewport stays where it was.
      final before = container.read(graphStandardViewportProvider);
      await tester.tap(find.text('✓'));
      await pumpFrames(tester, n: 10);
      final after = container.read(graphViewportProvider)!;
      expect(after.centerY, closeTo(before.centerY, 1e-3));
      expect(after.unitsPerPxY, closeTo(before.unitsPerPxY, 1e-4));
    });
  });

  group('sheet animation', () {
    testWidgets('dragging and the spring do not rebuild the list', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await pumpFrames(tester);
      final list = tester.widget(find.byType(FunctionListView));
      final handle = find.byKey(const ValueKey('graphSheetHandle'));
      final top = tester.getTopLeft(handle).dy;
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      // The sheet follows the finger …
      expect(tester.getTopLeft(handle).dy, greaterThan(top + 20));
      // … with the very same list widget: no rebuild of the content.
      expect(
        identical(tester.widget(find.byType(FunctionListView)), list),
        isTrue,
      );
      await gesture.up();
      await tester.pump();
      // Releasing picks the detent (one rebuild); the spring that
      // follows runs without further ones.
      if (find.byType(FunctionListView).evaluate().isNotEmpty) {
        final afterRelease = tester.widget(find.byType(FunctionListView));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          identical(tester.widget(find.byType(FunctionListView)), afterRelease),
          isTrue,
        );
      }
      await pumpFrames(tester);
    });
  });

  group('semantics', () {
    // Nearest Semantics annotation around the widget with [text].
    SemanticsProperties annotation(WidgetTester tester, String text) => tester
        .widget<Semantics>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Semantics))
              .first,
        )
        .properties;

    testWidgets('menu rows are buttons, grid and labels tell their state', (
      tester,
    ) async {
      await pumpGraph(tester);
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      expect(annotation(tester, 'Fit all functions').button, isTrue);
      expect(annotation(tester, 'Custom range…').button, isTrue);
      expect(annotation(tester, 'Grid').button, isTrue);
      expect(annotation(tester, 'Grid').checked, isTrue);
      await tester.tap(find.text('Grid'));
      await tester.pump();
      expect(annotation(tester, 'Grid').checked, isFalse);
      expect(annotation(tester, 'Axis labels').checked, isTrue);
    });

    testWidgets('"Add function" and the row menu entries are buttons', (
      tester,
    ) async {
      await pumpGraph(tester);
      expect(annotation(tester, 'Add function').button, isTrue);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      await tester.longPress(find.byKey(const ValueKey('graphRow:f')));
      await tester.pumpAndSettle();
      expect(annotation(tester, 'Duplicate').button, isTrue);
      expect(annotation(tester, 'Delete').button, isTrue);
    });

    testWidgets('the error icon carries the message as its label', (
      tester,
    ) async {
      await pumpGraph(tester);
      // An unknown variable is an error.
      defineFn(tester, 'f', rowOf('a'));
      await tester.pump();
      final icon = find.byKey(const ValueKey('icon:warning'));
      final props = tester
          .widget<Semantics>(
            find.ancestor(of: icon, matching: find.byType(Semantics)).first,
          )
          .properties;
      expect(props.button, isTrue);
      expect(props.label, '“a” is not defined');
    });
  });

  group('function list', () {
    testWidgets('peek chips show and hide', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      defineFn(tester, 'g', rowOf('2'));
      await tester.pump();
      // Handle down → peek.
      await tester.drag(
        find.byKey(const ValueKey('graphSheetHandle')),
        const Offset(0, 250),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Add function'), findsNothing);
      await tester.tap(find.text('f'));
      await tester.pump();
      final container = containerOf(tester);
      expect(
        container.read(workspaceProvider).functions['f']!.visible,
        isFalse,
      );
      await tester.tap(find.text('f'));
      await tester.pump();
      expect(container.read(workspaceProvider).functions['f']!.visible, isTrue);
    });

    testWidgets('dot toggles visibility', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('graphDot:f')));
      await tester.pump();
      expect(
        container.read(workspaceProvider).functions['f']!.visible,
        isFalse,
      );
    });

    testWidgets('eleventh function: hint instead of showing', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      const names = ['f', 'g', 'h', 'p', 'q', 'r', 'a', 'b', 'c', 'd', 'j'];
      for (final name in names.take(10)) {
        defineFn(tester, name, rowOf('x'));
      }
      defineFn(tester, names.last, rowOf('x'), visible: false);
      await tester.pump();
      final dot = find.byKey(ValueKey('graphDot:${names.last}'));
      await tester.scrollUntilVisible(
        dot,
        200,
        scrollable: find.descendant(
          of: find.byType(FunctionListSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(dot);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('At most 10 visible functions'), findsOneWidget);
      expect(
        container.read(workspaceProvider).functions[names.last]!.visible,
        isFalse,
      );
    });

    testWidgets('row menu: duplicate and delete with undo', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      final container = containerOf(tester);
      await tester.longPress(find.byKey(const ValueKey('graphRow:f')));
      await tester.pump();
      expect(find.text('Duplicate'), findsOneWidget);
      await tester.tap(find.text('Duplicate'));
      await tester.pump();
      expect(
        container.read(workspaceProvider).functions.containsKey('g'),
        isTrue,
      );
      await tester.longPress(find.byKey(const ValueKey('graphRow:f')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Delete'));
      await pumpFrames(tester, n: 10);
      expect(
        container.read(workspaceProvider).functions.containsKey('f'),
        isFalse,
      );
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(
        container.read(workspaceProvider).functions.containsKey('f'),
        isTrue,
      );
    });

    testWidgets('all names in use: "Add function" and "Duplicate" say so '
        'and replace nothing', (tester) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      final workspace = container.read(workspaceProvider.notifier);
      // `f` is a function (a row to duplicate), the rest are variables.
      workspace.defineFunction('f', rowOf('x'));
      workspace.toggleVisible('f');
      workspace.toggleVisible('f');
      for (final name in funcProposalOrder.skip(1)) {
        workspace.defineVariable(name, rowOf('5'), RationalValue.fromInt(5));
      }
      await pumpFrames(tester);
      final before = container.read(workspaceProvider);
      const message = 'All names are in use. Delete a definition first.';

      await tester.tap(find.text('Add function'));
      await pumpFrames(tester, n: 6);
      expect(find.text(message), findsOneWidget);
      expect(container.read(graphEditProvider).name, isNull);
      expect(container.read(workspaceProvider), same(before));
      await tester.pump(const Duration(seconds: 5));
      await pumpFrames(tester, n: 6);
      expect(find.text(message), findsNothing);

      await tester.longPress(find.byKey(const ValueKey('graphRow:f')));
      await tester.pump();
      await tester.tap(find.text('Duplicate'));
      await pumpFrames(tester, n: 6);
      expect(find.text(message), findsOneWidget);
      expect(container.read(workspaceProvider), same(before));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('error icon shows the message', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('a'));
      await tester.pump();
      expect(find.byKey(const ValueKey('icon:warning')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('icon:warning')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('“a” is not defined'), findsOneWidget);
    });

    testWidgets('hint for an empty visible range', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('0÷0'));
      await tester.pump();
      expect(find.text('Not defined in the visible range'), findsOneWidget);
    });
  });

  group('live editing', () {
    testWidgets('create with ＋, type, apply with =', (tester) async {
      await pumpGraph(tester);
      await tester.tap(find.text('Add function'));
      await pumpFrames(tester);
      expect(find.text('f(x) ='), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('key:x')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('key:plus')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('key:d1')));
      await tester.pump();
      final container = containerOf(tester);
      expect(
        container.read(workspaceProvider).functions['f']?.body,
        rowOf('x+1'),
      );
      expect(container.read(graphEditProvider).valid, isTrue);
      await tester.tap(find.byKey(const ValueKey('key:equals')));
      await pumpFrames(tester);
      expect(find.text('Add function'), findsOneWidget);
      expect(container.read(graphEditProvider).name, isNull);
    });

    testWidgets('an invalid draft marks stale', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('graphRow:f')));
      await pumpFrames(tester);
      await tester.tap(find.byKey(const ValueKey('key:plus')));
      await tester.pump();
      final container = containerOf(tester);
      expect(container.read(graphEditProvider).valid, isFalse);
      // The last valid body stays defined.
      expect(
        container.read(workspaceProvider).functions['f']?.body,
        rowOf('x'),
      );
    });

    testWidgets('tapping a row loads the body', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('graphRow:f')));
      await pumpFrames(tester);
      final container = containerOf(tester);
      expect(container.read(graphEditorProvider).root, rowOf('x'));
    });

    testWidgets('after the library closes the keys still type into the '
        'graph editor', (tester) async {
      await pumpGraph(tester);
      await tester.tap(find.text('Add function'));
      await pumpFrames(tester);
      final container = containerOf(tester);
      await tester.tap(find.text('ƒ'));
      await pumpFrames(tester, n: 10);
      expect(find.byType(LibrarySheet), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(LibrarySheet),
          matching: find.byKey(const ValueKey('icon:x')),
        ),
      );
      await pumpFrames(tester, n: 10);
      expect(find.byType(LibrarySheet), findsNothing);
      expect(container.read(graphEditProvider).name, 'f');
      await tester.tap(find.byKey(const ValueKey('key:d7')).hitTestable());
      await tester.pump();
      expect(container.read(graphEditorProvider).root, rowOf('7'));
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
    });

    testWidgets('after the custom range closes the keys still type into '
        'the graph editor', (tester) async {
      await pumpGraph(tester);
      await tester.tap(find.text('Add function'));
      await pumpFrames(tester);
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('icon:more')));
      await tester.pump();
      await tester.tap(find.text('Custom range…'));
      await pumpFrames(tester, n: 10);
      // The keypad of the sheet types into its fields …
      await tester.tap(find.text('x min'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('key:clear')).hitTestable());
      await tester.tap(find.byKey(const ValueKey('key:d5')).hitTestable());
      await tester.pump();
      expect(container.read(rangeFieldsProvider).fields.first, '5');
      expect(container.read(graphEditorProvider).root.nodes, isEmpty);
      await tester.tap(find.text('✓').hitTestable());
      await pumpFrames(tester, n: 10);
      expect(find.text('x min'), findsNothing);
      // … and the keypad of the graph editor into the function again.
      expect(container.read(graphEditProvider).name, 'f');
      await tester.tap(find.byKey(const ValueKey('key:d7')).hitTestable());
      await tester.pump();
      expect(container.read(graphEditorProvider).root, rowOf('7'));
      expect(container.read(calculatorEditorProvider).root.nodes, isEmpty);
    });
  });

  group('compilation', () {
    testWidgets('late binding: a variable change takes effect live', (
      tester,
    ) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineVariable('a', rowOf('2'), RationalValue.fromInt(2));
      defineFn(tester, 'f', rowOf('a×x'));
      await tester.pump();
      final compiled = container.read(graphFunctionsProvider).compiled;
      expect(compiled['f']!(3), 6);
      container
          .read(workspaceProvider.notifier)
          .defineVariable('a', rowOf('5'), RationalValue.fromInt(5));
      await tester.pump();
      final recompiled = container.read(graphFunctionsProvider).compiled;
      expect(recompiled['f']!(3), 15);
    });

    testWidgets('user functions are expanded inline', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'g', rowOf('x'));
      defineFn(
        tester,
        'f',
        MathRow([
          FuncNode(
            function: const UserFunctionRef('g'),
            args: [
              MathRow(const [CharNode('x')]),
            ],
          ),
        ]),
      );
      await tester.pump();
      final container = containerOf(tester);
      final compiled = container.read(graphFunctionsProvider).compiled;
      expect(compiled['f']!(3), 3);
    });

    testWidgets('a constant without x is error-free', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('3'));
      await tester.pump();
      final container = containerOf(tester);
      final graph = container.read(graphFunctionsProvider);
      expect(graph.errors, isEmpty);
      expect(graph.empty, isNot(contains('f')));
    });

    testWidgets('the error message uses the existing texts', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('a'));
      await tester.pump();
      final container = containerOf(tester);
      final error = container.read(graphFunctionsProvider).errors['f'];
      expect(error, isNotNull);
      final l10n = AppLocalizations.of(tester.element(find.byType(GraphPage)));
      expect(errorMessage(l10n, error!), '“a” is not defined');
    });
  });
}
