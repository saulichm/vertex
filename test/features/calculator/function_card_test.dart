import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/features/calculator/input_zone.dart';
import 'package:vertex/graph_render/mini_graph.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/definitions.dart';
import 'package:vertex/state/editor_events.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

/// Full app (areas + canvas + real isolates), starts at the calculator.
Future<void> pumpBridge(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(child: VertexApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Finder key(String id) => find.byKey(ValueKey('key:$id'));

Future<void> tapKey(WidgetTester tester, String id) async {
  await tester.tap(key(id));
  await tester.pump();
}

/// Types 2x + 1 (free x → function card).
Future<void> typeFunc(WidgetTester tester) async {
  for (final id in ['d2', 'mul', 'x', 'plus', 'd1']) {
    await tapKey(tester, id);
  }
}

/// Pumps through the flight (320 ms) + area switch.
///
/// Auto-fit/POI isolates do not run under FakeAsync (they hang
/// silently); the flow with a real isolate is in
/// `test/state/graph_bridge_test.dart`.
Future<void> settleSwitch(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Opens the history sheet.
Future<void> showHistory(WidgetTester tester) async {
  await tester.tap(find.textContaining('Show history'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// In the history sheet (the last calculation is in the display behind
/// it as well).
Finder inHistory(Finder matching) =>
    find.descendant(of: find.byType(HistoryStream), matching: matching);

final Finder historyGraph = inHistory(
  find.byKey(const ValueKey('funcCard:graph')),
);

void main() {
  testWidgets(
    'graph uses the free result area and stays in the same place before/after =',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpBridge(tester);
      final display = tester.getRect(find.byType(InputZone));
      final keypad = tester.getRect(key('d7'));
      await typeFunc(tester);
      final preview = find.byKey(const ValueKey('functionPreview'));
      final rect = tester.getRect(preview);
      expect(rect.height, 76);
      expect(rect.width, 358);
      expect(tester.getSize(find.byType(MiniGraph)), const Size(104, 56));
      expect(tester.getRect(find.byType(InputZone)), display);
      expect(tester.getRect(key('d7')), keypad);
      expect(
        tester.getSize(find.byKey(const ValueKey('funcCard:graph'))).height,
        40,
      );
      await tapKey(tester, 'equals');
      // Expression and card stay: no doubled expression in the flight.
      expect(containerOf(tester).read(lastCommitProvider), isNull);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(preview), rect);
      expect(tester.getRect(find.byType(InputZone)), display);
      expect(tester.getRect(key('d7')), keypad);
    },
  );

  testWidgets(
    'graph flight starts at the mini graph even with a scaled landscape display',
    (tester) async {
      tester.view.physicalSize = const Size(667, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpBridge(tester);
      await typeFunc(tester);
      final mini = tester.renderObject<RenderBox>(find.byType(MiniGraph));
      final expected = MatrixUtils.transformRect(
        mini.getTransformTo(null),
        Offset.zero & mini.size,
      );
      await tester.tap(find.byKey(const ValueKey('funcCard:graph')));
      await tester.pump();
      final flight = tester.widget<Positioned>(
        find.byKey(const ValueKey('graphMorphFlight')),
      );
      expect(flight.left, closeTo(expected.left, 0.01));
      expect(flight.top, closeTo(expected.top, 0.01));
      expect(flight.width, closeTo(expected.width, 0.01));
      expect(flight.height, closeTo(expected.height, 0.01));
      await settleSwitch(tester);
    },
  );

  group('UC5 preview → graph', () {
    testWidgets('preview shows the card with mini graph and actions', (
      tester,
    ) async {
      await pumpBridge(tester);
      await typeFunc(tester);
      expect(find.text('Function of x'), findsOneWidget);
      expect(find.byType(MiniGraph), findsOneWidget);
      expect(find.byKey(const ValueKey('funcCard:graph')), findsOneWidget);
      expect(find.byKey(const ValueKey('funcCard:table')), findsOneWidget);
    });

    testWidgets('history shows the card after a commit', (tester) async {
      await pumpBridge(tester);
      await typeFunc(tester);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final history = containerOf(tester).read(historyProvider);
      expect(history.entries.single.kind, HistoryKind.function);
      await showHistory(tester);
      expect(inHistory(find.text('Function of x')), findsOneWidget);
      expect(inHistory(find.byType(MiniGraph)), findsOneWidget);
    });

    testWidgets('Graph ▸ in the history defines f, shows it, morphs and closes '
        'the sheet', (tester) async {
      await pumpBridge(tester);
      await typeFunc(tester);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      await showHistory(tester);
      await tester.tap(historyGraph);
      await tester.pump(const Duration(milliseconds: 100));
      // The morph flight is running (320 ms).
      expect(find.byKey(const ValueKey('graphMorphFlight')), findsOneWidget);
      await settleSwitch(tester);
      expect(find.byKey(const ValueKey('graphMorphFlight')), findsNothing);
      // The sheet closed: the graph is what the user sees.
      expect(find.byType(HistoryStream), findsNothing);
      final container = containerOf(tester);
      expect(container.read(activeAreaProvider), AppArea.graph);
      final def = container.read(workspaceProvider).functions['f'];
      expect(def, isNotNull);
      expect(def!.visible, isTrue);
      expect(def.body, container.read(historyProvider).entries.single.input);
      // Visible: function row in the sheet.
      expect(find.byKey(const ValueKey('graphRow:f')), findsOneWidget);
    });

    testWidgets('Graph ▸ assigns the next free name', (tester) async {
      await pumpBridge(tester);
      final container = containerOf(tester);
      final workspace = container.read(workspaceProvider.notifier);
      workspace.defineFunction('f', MathRow([const CharNode('x')]));
      workspace.defineFunction(
        'g',
        MathRow([const CharNode('x'), const CharNode('x')]),
      );
      await typeFunc(tester);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      await showHistory(tester);
      await tester.tap(historyGraph);
      await settleSwitch(tester);
      final functions = container.read(workspaceProvider).functions;
      expect(functions['h'], isNotNull);
      expect(functions['h']!.visible, isTrue);
      expect(functions['f']!.body.nodes, hasLength(1));
    });

    testWidgets('Graph ▸ only makes a match with the same body visible', (
      tester,
    ) async {
      await pumpBridge(tester);
      await typeFunc(tester);
      final container = containerOf(tester);
      final body = container.read(calculatorEditorProvider).root;
      final workspace = container.read(workspaceProvider.notifier);
      workspace.defineFunction('f', body);
      workspace.toggleVisible('f');
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      await showHistory(tester);
      await tester.tap(historyGraph);
      await settleSwitch(tester);
      final functions = container.read(workspaceProvider).functions;
      expect(functions.keys, ['f']);
      expect(functions['f']!.visible, isTrue);
      expect(container.read(activeAreaProvider), AppArea.graph);
    });
  });

  group('all names in use', () {
    /// Takes every name: with variables, or with functions `x`.
    void takeAllNames(WidgetTester tester, {required bool functions}) {
      final workspace = containerOf(tester).read(workspaceProvider.notifier);
      for (final name in funcProposalOrder) {
        if (functions) {
          workspace.defineFunction(name, MathRow(const [CharNode('x')]));
        } else {
          workspace.defineVariable(
            name,
            MathRow(const [CharNode('5')]),
            RationalValue.fromInt(5),
          );
        }
      }
    }

    for (final functions in [false, true]) {
      final kind = functions ? 'functions' : 'variables';
      testWidgets('Graph ▸ with 22 $kind: a message, nothing is replaced', (
        tester,
      ) async {
        await pumpBridge(tester);
        takeAllNames(tester, functions: functions);
        await typeFunc(tester);
        final container = containerOf(tester);
        final before = container.read(workspaceProvider);
        await tester.tap(find.byKey(const ValueKey('funcCard:graph')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.text('All names are in use. Delete a definition first.'),
          findsOneWidget,
        );
        expect(container.read(workspaceProvider), same(before));
        expect(container.read(activeAreaProvider), AppArea.calculator);
        expect(find.byKey(const ValueKey('graphMorphFlight')), findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('Table: the column has no borrowed name', (tester) async {
      await pumpBridge(tester);
      takeAllNames(tester, functions: true);
      await typeFunc(tester);
      await tester.tap(find.byKey(const ValueKey('funcCard:table')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Table of values'), findsOneWidget);
      // The column header (right-aligned), not the `y` key.
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.data == 'y' && w.textAlign == TextAlign.right,
        ),
        findsOneWidget,
      );
      expect(find.text('f(x)'), findsNothing);
      // 2·0 + 1, not the value of the function `f`.
      expect(find.text('1'), findsWidgets);
    });
  });

  group('UC9 card → table', () {
    testWidgets('Table opens the table of values sheet (suggestion f)', (
      tester,
    ) async {
      await pumpBridge(tester);
      await typeFunc(tester);
      await tester.tap(find.byKey(const ValueKey('funcCard:table')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Table of values'), findsOneWidget);
      expect(find.text('f(x)'), findsOneWidget);
      // Start 0, step 1: f(0) = 1 (x and f columns), everything defined.
      expect(find.text('—'), findsNothing);
      expect(find.text('1'), findsWidgets);
    });
  });
}
