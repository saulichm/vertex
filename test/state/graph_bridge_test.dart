import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/definitions.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/graph_bridge.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

void main() {
  ProviderContainer container() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  // Real zone (no testWidgets): the auto-fit isolate runs for real.
  group('defineAndShowFunction', () {
    test('defines, switches, fits, selects', () async {
      final c = container();
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      final name = await c.read(graphBridgeProvider)(rowOf('2×x+1'));
      expect(name, 'f');
      final def = c.read(workspaceProvider).functions['f'];
      expect(def, isNotNull);
      expect(def!.visible, isTrue);
      expect(c.read(activeAreaProvider), AppArea.graph);
      final viewport = c.read(graphViewportProvider);
      expect(viewport, isNotNull);
      final selection = c.read(graphSelectionProvider);
      expect(selection.name, 'f');
      // Trace in the middle of the range (2x + 1: zero −0.5 in view).
      final view = PlotViewport.fromGraph(viewport!, const Size(800, 600));
      expect(selection.traceX, moreOrLessEquals((view.xMin + view.xMax) / 2));
      expect(view.xMin, lessThan(-0.5));
      expect(view.xMax, greaterThan(-0.5));
    });

    test('assigns the next free name', () async {
      final c = container();
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      c.read(workspaceProvider.notifier).defineFunction('f', rowOf('x'));
      c.read(workspaceProvider.notifier).defineFunction('g', rowOf('2x'));
      final name = await c.read(graphBridgeProvider)(rowOf('2×x+1'));
      expect(name, 'h');
      expect(c.read(workspaceProvider).functions['h']!.visible, isTrue);
      expect(c.read(graphViewportProvider), isNotNull);
    });

    test(
      'all names taken by variables: nothing is defined or replaced',
      () async {
        final c = container();
        c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
        final workspace = c.read(workspaceProvider.notifier);
        for (final name in funcProposalOrder) {
          workspace.defineVariable(name, rowOf('5'), RationalValue.fromInt(5));
        }
        final before = c.read(workspaceProvider);
        final name = await c.read(graphBridgeProvider)(rowOf('2×x+1'));
        expect(name, isNull);
        final after = c.read(workspaceProvider);
        expect(after.variables.keys, before.variables.keys);
        expect(after.variables['f']!.value, RationalValue.fromInt(5));
        expect(after.functions, isEmpty);
        expect(c.read(activeAreaProvider), AppArea.calculator);
        expect(c.read(graphSelectionProvider), GraphSelection.none);
      },
    );

    test('all names taken by functions: no other function is shown in '
        'its place', () async {
      final c = container();
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      final workspace = c.read(workspaceProvider.notifier);
      for (final name in funcProposalOrder) {
        workspace.defineFunction(name, rowOf('x'));
      }
      // `x` is the body of every function: a new body has no match.
      final name = await c.read(graphBridgeProvider)(rowOf('2×x+1'));
      expect(name, isNull);
      final after = c.read(workspaceProvider);
      expect(after.functions['f']!.body, rowOf('x'));
      expect(after.functions, hasLength(funcProposalOrder.length));
      expect(c.read(activeAreaProvider), AppArea.calculator);
      expect(c.read(graphSelectionProvider), GraphSelection.none);
    });

    test('all names taken: a function with the same body is still '
        'shown', () async {
      final c = container();
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      final workspace = c.read(workspaceProvider.notifier);
      for (final name in funcProposalOrder) {
        workspace.defineFunction(name, rowOf(name == 'h' ? '2×x+1' : 'x'));
      }
      final name = await c.read(graphBridgeProvider)(rowOf('2×x+1'));
      expect(name, 'h');
      expect(c.read(activeAreaProvider), AppArea.graph);
      expect(c.read(graphSelectionProvider).name, 'h');
    });

    test('a failed auto-fit still defines, shows and selects', () async {
      final c = ProviderContainer(
        overrides: [
          analysisRunnerProvider.overrideWithValue(
            <R>(entry, payload) async => throw StateError('isolate'),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) {};
      addTearDown(() => debugPrint = original);
      final name = await c.read(graphBridgeProvider)(rowOf('2×x+1'));
      expect(name, 'f');
      expect(c.read(workspaceProvider).functions['f']!.visible, isTrue);
      expect(c.read(activeAreaProvider), AppArea.graph);
      expect(c.read(graphViewportProvider), isNull);
      expect(c.read(graphSelectionProvider).name, 'f');
    });

    test('a match with the same body is only made visible', () async {
      final c = container();
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      final body = rowOf('2×x+1');
      c.read(workspaceProvider.notifier).defineFunction('f', body);
      c.read(workspaceProvider.notifier).toggleVisible('f');
      final name = await c.read(graphBridgeProvider)(body);
      expect(name, 'f');
      final functions = c.read(workspaceProvider).functions;
      expect(functions.keys, ['f']);
      expect(functions['f']!.visible, isTrue);
    });
  });
}
