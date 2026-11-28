import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/features/graph/point_card.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

Future<void> pumpGraph(
  WidgetTester tester, {
  bool mockPois = false,
  List<Poi>? pois,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      // Inline (type inference): `Override` is internal in Riverpod 3.
      overrides: [
        if (pois != null)
          poiProvider.overrideWithValue(AsyncValue.data(pois))
        else if (mockPois)
          // Hard-wired POIs for x² − 2 (instead of the isolate analysis;
          // isolates do not run in the FakeAsync test zone).
          poiProvider.overrideWithValue(
            AsyncValue.data([
              Poi(type: PoiType.zero, x: -math.sqrt2, y: 0),
              Poi(type: PoiType.zero, x: math.sqrt2, y: 0),
              const Poi(type: PoiType.minimum, x: 0, y: -2),
              const Poi(type: PoiType.yIntercept, x: 0, y: -2),
            ]),
          ),
      ],
      child: VertexApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text('Graph').first);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Collapses the sheet to peek (88 dp) so tap points are free.
Future<void> collapseSheet(WidgetTester tester) async {
  await tester.drag(
    find.byKey(const ValueKey('graphSheetHandle')),
    const Offset(0, 250),
  );
  await tester.pump(const Duration(milliseconds: 500));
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

/// Canvas origin (global) + standard viewport from the provider size.
({Offset origin, PlotViewport view}) geometry(WidgetTester tester) {
  final container = containerOf(tester);
  final size = container.read(graphCanvasSizeProvider);
  return (
    origin: tester.getTopLeft(find.byType(GraphCanvas)),
    view: PlotViewport.fromGraph(
      container.read(graphStandardViewportProvider),
      size,
    ),
  );
}

/// Global tap point for world coordinates.
Offset at(WidgetTester tester, double worldX, double worldY) {
  final g = geometry(tester);
  final p = g.view.toScreen(worldX, worldY);
  return g.origin + p;
}

Future<void> pumpFrames(WidgetTester tester, {int n = 10}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Waits for the debounce timer (POI analysis fires 150 ms after selection).
Future<void> settleTimers(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('trace and selection', () {
    testWidgets('a tap on a curve selects the function with trace and card', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      // World (2, 2) lies on the curve.
      await tester.tapAt(at(tester, 2, 2));
      await tester.pump();
      final selection = container.read(graphSelectionProvider);
      expect(selection.name, 'f');
      expect(selection.traceX, closeTo(2, 0.05));
      expect(find.byType(PointCard), findsOneWidget);
      expect(find.text('f'), findsWidgets);
      await settleTimers(tester);
    });

    testWidgets('a tap on empty space clears the selection', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      await tester.tapAt(at(tester, 2, 2));
      await tester.pump();
      expect(container.read(graphSelectionProvider).name, 'f');
      // World (−9, −5): far from the curve (f(−9) = 79), below the
      // point card (the origin is above the sheet, concept 8.2).
      await tester.tapAt(at(tester, -9, -5));
      await tester.pump();
      expect(container.read(graphSelectionProvider), GraphSelection.none);
      expect(find.byType(PointCard), findsNothing);
      await settleTimers(tester);
    });

    testWidgets('a trace drag moves the trace without panning', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      final from = at(tester, -2, 2);
      final gesture = await tester.startGesture(from);
      await gesture.moveTo(at(tester, 1.3, -0.31));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      final selection = container.read(graphSelectionProvider);
      expect(selection.name, 'f');
      expect(selection.traceX, closeTo(1.3, 0.1));
      // No pan: viewport unchanged (standard).
      final standard = container.read(graphStandardViewportProvider);
      final viewport = container.read(graphViewportProvider) ?? standard;
      expect(viewport.centerX, standard.centerX);
      expect(viewport.unitsPerPxX, standard.unitsPerPxX);
      expect(find.byType(PointCard), findsOneWidget);
      await settleTimers(tester);
    });

    testWidgets('the card shows a point of the curve (one x for both)', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final gesture = await tester.startGesture(at(tester, -2, 2));
      // Between two short decimals: 1.3075 at 0.025 units per pixel.
      await gesture.moveTo(at(tester, 1.3, -0.31) + const Offset(0.3, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      // x = 1.31 and y = 1.31² − 2, not y at the unrounded x.
      expect(find.text('(1.31 \u2502 −0.2839)'), findsOneWidget);
      await settleTimers(tester);
    });

    testWidgets('snap locks onto the zero', (tester) async {
      await pumpGraph(tester, mockPois: true);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      await tester.tapAt(at(tester, 2, 2));
      await tester.pump();
      // Release near the zero √2 ≈ 1.414 (within 12 dp).
      final gesture = await tester.startGesture(at(tester, 2, 2));
      await gesture.moveTo(at(tester, 1.3, -0.31));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      final selection = container.read(graphSelectionProvider);
      expect(selection.poi?.type, PoiType.zero);
      expect(selection.traceX, closeTo(math.sqrt2, 1e-9));
      expect(find.text('Zero'), findsOneWidget);
      await settleTimers(tester);
    });

    testWidgets('no snap to a POI above or below the screen', (tester) async {
      // 40 − x²: the maximum (0, 40) lies far above the standard view.
      await pumpGraph(
        tester,
        pois: const [Poi(type: PoiType.maximum, x: 0, y: 40)],
      );
      defineFn(
        tester,
        'f',
        MathRow([
          const CharNode('4'),
          const CharNode('0'),
          const CharNode('−'),
          const CharNode('x'),
          SupNode(exponent: rowOf('2')),
        ]),
      );
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      await tester.tapAt(at(tester, 6.2, 1.56));
      await tester.pump();
      final gesture = await tester.startGesture(at(tester, 6.2, 1.56));
      await gesture.moveTo(at(tester, 0.2, 1.56));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      final selection = container.read(graphSelectionProvider);
      expect(selection.name, 'f');
      expect(selection.poi, isNull);
      expect(selection.traceX, closeTo(0.2, 0.05));
      await settleTimers(tester);
    });

    testWidgets('a tap on a POI shows the POI card', (tester) async {
      await pumpGraph(tester, mockPois: true);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      await tester.tapAt(at(tester, 2, 2));
      await tester.pump();
      // Left zero: the card above (2, 2) covers the right one.
      await tester.tapAt(at(tester, -math.sqrt2, 0));
      await tester.pump();
      final selection = container.read(graphSelectionProvider);
      expect(selection.poi?.type, PoiType.zero);
      expect(find.text('Zero'), findsOneWidget);
      await settleTimers(tester);
    });

    testWidgets('a long press starts the trace with the magnifier', (
      tester,
    ) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      final gesture = await tester.startGesture(at(tester, 2, 2));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RawMagnifier), findsOneWidget);
      expect(find.byType(PointCard), findsOneWidget);
      expect(container.read(graphSelectionProvider).name, isNull);
      await gesture.moveTo(at(tester, 0, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(find.byType(RawMagnifier), findsNothing);
      final selection = container.read(graphSelectionProvider);
      expect(selection.name, 'f');
      expect(selection.traceX, closeTo(0, 0.1));
      await settleTimers(tester);
    });

    testWidgets('an outdated selection counts as none', (tester) async {
      await pumpGraph(tester);
      defineFn(tester, 'f', xSquaredMinus2());
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      await tester.tapAt(at(tester, 2, 2));
      await tester.pump();
      expect(find.byType(PointCard), findsOneWidget);
      container.read(workspaceProvider.notifier).toggleVisible('f');
      await tester.pump();
      expect(find.byType(PointCard), findsNothing);
      await settleTimers(tester);
    });
  });

  group('UC8 take over an intersection', () {
    testWidgets('tap the intersection → card → insert into the calculator', (
      tester,
    ) async {
      await pumpGraph(
        tester,
        pois: [const Poi(type: PoiType.intersection, x: 0, y: 0, other: 'g')],
      );
      defineFn(tester, 'f', xSquaredMinus2());
      defineFn(tester, 'g', rowOf('2x'));
      await tester.pump();
      await collapseSheet(tester);
      final container = containerOf(tester);
      await tester.tapAt(at(tester, 2, 2));
      await tester.pump();
      expect(container.read(graphSelectionProvider).name, 'f');
      await tester.tapAt(at(tester, 0, 0));
      await tester.pump();
      expect(find.text('Intersection with g'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pointCard:insert')));
      await tester.pump();
      expect(container.read(activeAreaProvider), AppArea.calculator);
      final root = container.read(calculatorEditorProvider).root;
      final chips = [
        for (final n in root.nodes)
          if (n is ValueChipNode) n,
      ];
      expect(chips, hasLength(1));
      expect(chips.single.value, RealValue(0));
      await settleTimers(tester);
    });
  });
}
