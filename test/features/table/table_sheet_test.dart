import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/table/table_sheet.dart';
import 'package:vertex/graph_render/grid.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/model/viewport.dart';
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

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

/// x² − 2 as an editor row.
MathRow xSquaredMinus2() => MathRow([
  const CharNode('x'),
  SupNode(exponent: rowOf('2')),
  const CharNode('−'),
  const CharNode('2'),
]);

void defineFn(WidgetTester tester, String name, MathRow body) {
  containerOf(tester)
      .read(workspaceProvider.notifier)
      .defineFunction(name, body);
}

/// Opens the table via the row menu (long press → table).
Future<void> openGraphTable(WidgetTester tester, String name) async {
  await tester.longPress(find.byKey(ValueKey('graphRow:$name')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Table'));
  await tester.pumpAndSettle();
}

/// Opens a calculator table via a helper button.
Future<void> openCalcTable(WidgetTester tester, MathRow body) async {
  await pumpVx(
    tester,
    Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => showTableSheet(
          context,
          ref,
          source: TableSource.calculator,
          columns: [TableColumn(body: body)],
        ),
        child: const Text('open'),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('table from the graph', () {
    testWidgets('shows columns and rows with graph defaults', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await openGraphTable(tester, 'f');
      expect(find.text('Table of values'), findsOneWidget);
      expect(find.text('f(x)'), findsOneWidget);
      // Start −10 (left edge), step 2 (grid spacing).
      expect(find.text('98'), findsOneWidget); // (−10)² − 2
      expect(find.text('62'), findsOneWidget); // (−8)² − 2
    });

    testWidgets('↑ Earlier values moves the start back', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await openGraphTable(tester, 'f');
      await tester.tap(find.byKey(const ValueKey('tableSheet:earlier')));
      await tester.pump();
      // Start −10 − 20·2 = −50.
      expect(find.text('2498'), findsOneWidget); // (−50)² − 2
    });

    testWidgets('change the start field via the keypad (live)', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await openGraphTable(tester, 'f');
      expect(find.byType(VertexKeypad), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tableField:start')));
      await tester.pump();
      expect(find.byType(VertexKeypad), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('key:clear')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('key:d0')));
      await tester.pump();
      // Start 0: first row (0, −2).
      expect(find.text('−2'), findsWidgets);
      // ✓ moves on to the step, a second ✓ closes the keypad.
      await tester.tap(find.text('✓'));
      await tester.pump();
      await tester.tap(find.text('✓'));
      await tester.pump();
      expect(find.byType(VertexKeypad), findsNothing);
    });

    testWidgets('a row tap jumps there with the trace', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await openGraphTable(tester, 'f');
      final container = containerOf(tester);
      await tester.tap(find.byKey(const ValueKey('tableRow:1')));
      await tester.pumpAndSettle();
      expect(find.text('Table of values'), findsNothing);
      final selection = container.read(graphSelectionProvider);
      expect(selection.name, 'f');
      expect(selection.traceX, -10);
    });

    testWidgets('at most 4 columns (x + 3)', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      defineFn(tester, 'g', rowOf('2x'));
      defineFn(tester, 'h', rowOf('3x'));
      defineFn(tester, 'p', rowOf('4x'));
      defineFn(tester, 'q', rowOf('5x'));
      await tester.pump();
      await openGraphTable(tester, 'f');
      expect(find.text('f(x)'), findsOneWidget);
      expect(find.text('g(x)'), findsOneWidget);
      expect(find.text('h(x)'), findsOneWidget);
      expect(find.text('p(x)'), findsNothing);
      expect(find.text('q(x)'), findsNothing);
    });
  });

  group('table from the graph: opened row, step and jump', () {
    testWidgets('the long-pressed function is shown even when hidden', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      defineFn(tester, 'g', rowOf('2x'));
      defineFn(tester, 'h', rowOf('3x'));
      defineFn(tester, 'p', rowOf('4x'));
      containerOf(tester).read(workspaceProvider.notifier).toggleVisible('f');
      await tester.pump();
      await openGraphTable(tester, 'f');
      // f first with values, then the visible ones up to three columns.
      expect(find.text('f(x)'), findsOneWidget);
      expect(find.text('g(x)'), findsOneWidget);
      expect(find.text('h(x)'), findsOneWidget);
      expect(find.text('p(x)'), findsNothing);
      expect(find.text('—'), findsNothing);
    });

    testWidgets('DEG with a trigonometric function: step of the degree grid', (
      tester,
    ) async {
      await pumpGraph(tester);
      final container = containerOf(tester);
      container.read(settingsProvider.notifier).setAngleMode(AngleMode.deg);
      defineFn(
        tester,
        'f',
        MathRow([
          FuncNode(function: const BuiltinRef('sin'), args: [rowOf('x')]),
        ]),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await openGraphTable(tester, 'f');
      final step = double.parse(container.read(tableFieldsProvider).fields[1]);
      expect(GridMath.degreeSteps, contains(step));
    });

    testWidgets('huge steps are formatted like range bounds, not as e+13', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      final container = containerOf(tester);
      container
          .read(graphViewportProvider.notifier)
          .setViewport(
            const GraphViewport(
              centerX: 0,
              centerY: 0,
              unitsPerPxX: 1e11,
              unitsPerPxY: 1e11,
            ),
          );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await openGraphTable(tester, 'f');
      expect(container.read(tableFieldsProvider).fields[1], '10000000000000');
      expect(find.text('10000000000000'), findsOneWidget);
      expect(find.textContaining('e+'), findsNothing);
    });

    testWidgets('step 0 shows a hint instead of endless equal rows', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      await openGraphTable(tester, 'f');
      await tester.tap(find.byKey(const ValueKey('tableField:step')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('key:clear')));
      await tester.pump();
      expect(find.text('Step must not be 0'), findsOneWidget);
      expect(find.byKey(const ValueKey('tableRow:1')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('key:d2')));
      await tester.pump();
      expect(find.text('Step must not be 0'), findsNothing);
      expect(find.byKey(const ValueKey('tableRow:1')), findsOneWidget);
    });

    testWidgets('x values are clean decimals (0.3, not 0.30000000000000004)', (
      tester,
    ) async {
      await pumpGraph(tester);
      // 1/(x − 0.3) has a gap exactly at 0.3.
      defineFn(
        tester,
        'f',
        MathRow([
          FractionNode(numerator: rowOf('1'), denominator: rowOf('x−0.3')),
        ]),
      );
      await tester.pump();
      await openGraphTable(tester, 'f');
      final container = containerOf(tester);
      container.read(tableFieldsProvider.notifier).reset(['0', '0.1']);
      await tester.pump();
      // Row 4 is x = 0.3: undefined, not 1.8×10¹⁶.
      final row = find.byKey(const ValueKey('tableRow:4'));
      expect(
        find.descendant(of: row, matching: find.text('0.3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('—')),
        findsOneWidget,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(container.read(graphSelectionProvider).traceX, 0.3);
    });

    testWidgets('a row tap brings the point into view', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      await openGraphTable(tester, 'f');
      final container = containerOf(tester);
      container.read(tableFieldsProvider.notifier).reset(['500', '1']);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tableRow:1')));
      await tester.pumpAndSettle();
      final viewport = container.read(graphViewportProvider)!;
      final view = PlotViewport.fromGraph(
        viewport,
        container.read(graphCanvasSizeProvider),
      );
      expect(container.read(graphSelectionProvider).traceX, 500);
      expect(view.xMin, lessThan(500));
      expect(view.xMax, greaterThan(500));
      expect(view.yMin, lessThan(500));
      expect(view.yMax, greaterThan(500));
    });

    testWidgets('the close button is labelled and 44 dp', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', rowOf('x'));
      await tester.pump();
      await openGraphTable(tester, 'f');
      final close = find.byKey(const ValueKey('tableSheet:close'));
      expect(tester.getSize(close), const Size(44, 44));
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
    });
  });

  group('table from the calculator', () {
    testWidgets('defaults 0/1, a column without a name reads y', (
      tester,
    ) async {
      await openCalcTable(tester, xSquaredMinus2());
      expect(find.text('Table of values'), findsOneWidget);
      expect(find.text('y'), findsOneWidget);
      expect(find.text('f(x)'), findsNothing);
      expect(find.text('−2'), findsWidgets); // (0, −2)
      expect(find.text('−1'), findsWidgets); // (1, −1)
    });

    testWidgets('a row tap copies the value', (tester) async {
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboard = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await openCalcTable(tester, xSquaredMinus2());
      await tester.tap(find.byKey(const ValueKey('tableRow:1')));
      await tester.pump();
      expect(clipboard, '−2');
      expect(find.text('Copied'), findsOneWidget);
    });

    testWidgets('undefined shows — and does not copy', (tester) async {
      String? clipboard = 'unchanged';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboard = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await openCalcTable(tester, rowOf('1÷x'));
      // First row x = 0: 1/0 undefined.
      expect(find.text('—'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tableRow:1')));
      await tester.pump();
      expect(clipboard, 'unchanged');
      expect(find.text('Copied'), findsNothing);
    });
  });
}
