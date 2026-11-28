import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/features/graph/function_list_sheet.dart';
import 'package:vertex/features/graph/function_panel.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/graph_render/grid_painter.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

/// Phone in portrait (390 × 844, dpr 1).
void setPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> pumpGraph(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(child: VertexApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text('Graph').first);
  await pumpFrames(tester);
}

/// Drives springs and viewport animations.
Future<void> pumpFrames(WidgetTester tester, {int n = 20}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Live viewport of the canvas (from the grid painter).
PlotViewport liveViewport(WidgetTester tester) {
  final painter = tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((w) => w.painter)
      .whereType<GridPainter>()
      .first;
  return painter.controller.currentViewport!;
}

/// Top edge of the sheet (global).
double sheetTop(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(const ValueKey('graphSheetHandle'))).dy;

/// Origin (global) in the live viewport.
Offset originOnScreen(WidgetTester tester) {
  final canvas = tester.getTopLeft(find.byType(GraphCanvas));
  return canvas + liveViewport(tester).toScreen(0, 0);
}

/// Checks: origin centered in the visible range above the sheet.
void expectOriginAboveSheet(WidgetTester tester) {
  final canvas = tester.getRect(find.byType(GraphCanvas));
  final top = sheetTop(tester);
  final origin = originOnScreen(tester);
  expect(origin.dy, greaterThan(canvas.top));
  expect(origin.dy, lessThan(top));
  expect(origin.dy, closeTo((canvas.top + top) / 2, 1));
  // Negative y values are visible above the sheet (symmetric).
  final view = liveViewport(tester);
  final (_, yAtSheet) = view.toWorld(Offset(0, top - canvas.top));
  expect(yAtSheet, lessThan(-5));
}

MathRow sinX() => MathRow([
  FuncNode(
    function: const BuiltinRef('sin'),
    args: [
      MathRow(const [CharNode('x')]),
    ],
  ),
]);

void main() {
  group('standard viewport above the sheet (390 × 844)', () {
    testWidgets('empty list: compact sheet, origin above it', (tester) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      final canvas = tester.getRect(find.byType(GraphCanvas));
      // Compact half detent: handle + hint + "Add function", as tall as
      // that content.
      final content = container.read(functionSheetContentProvider)!;
      final height = canvas.bottom - sheetTop(tester);
      expect(height, closeTo(24 + content, 0.5));
      expect(height, lessThan(canvas.height * 0.3));
      expect(container.read(graphObscuredBottomProvider), closeTo(height, 0.5));
      expect(container.read(graphViewportProvider), isNull);
      expectOriginAboveSheet(tester);
    });

    testWidgets('with a function: sheet as tall as its rows, origin follows', (
      tester,
    ) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      final canvas = tester.getRect(find.byType(GraphCanvas));
      // Handle + one row + "Add function": far less than half.
      final content = container.read(functionSheetContentProvider)!;
      final height = canvas.bottom - sheetTop(tester);
      expect(height, closeTo(24 + content, 1));
      expect(height, lessThan(canvas.height * 0.25));
      expect(find.text('Add function'), findsOneWidget);
      // The standard stays `null` (follows the sheet, not stored).
      expect(container.read(graphViewportProvider), isNull);
      expectOriginAboveSheet(tester);
    });

    testWidgets('a long list is capped at half the height and scrolls', (
      tester,
    ) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      for (final name in ['f', 'g', 'h', 'p', 'q', 'r', 's', 't', 'u', 'v']) {
        container
            .read(workspaceProvider.notifier)
            .defineFunction(name, MathRow(const [CharNode('x')]));
      }
      await pumpFrames(tester);
      final canvas = tester.getRect(find.byType(GraphCanvas));
      expect(canvas.bottom - sheetTop(tester), closeTo(canvas.height * 0.5, 1));
      // The last row is reached by scrolling the list.
      final list = find.descendant(
        of: find.byType(FunctionListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('graphRow:v')),
        80,
        scrollable: list,
      );
      expect(find.byKey(const ValueKey('graphRow:v')), findsOneWidget);
      expectOriginAboveSheet(tester);
    });

    testWidgets('rows added later let the sheet grow', (tester) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      final canvas = tester.getRect(find.byType(GraphCanvas));
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      final one = canvas.bottom - sheetTop(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('g', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      final two = canvas.bottom - sheetTop(tester);
      expect(two, greaterThan(one + 30));
      expectOriginAboveSheet(tester);
    });

    testWidgets('⌂ returns to the standard above the sheet', (tester) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      final canvas = tester.getRect(find.byType(GraphCanvas));
      await tester.dragFrom(
        Offset(canvas.center.dx, canvas.top + 80),
        const Offset(60, 120),
      );
      await pumpFrames(tester);
      expect(container.read(graphViewportProvider), isNotNull);
      await tester.tap(find.byKey(const ValueKey('icon:home')));
      await pumpFrames(tester);
      expect(container.read(graphViewportProvider), isNull);
      expectOriginAboveSheet(tester);
    });
  });

  group('editing and hit areas on the phone (390 × 844)', () {
    testWidgets('the edit sheet leaves the x axis in sight', (tester) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      await tester.tap(find.text('Add function'));
      await pumpFrames(tester, n: 40);
      expect(tester.takeException(), isNull);
      expect(container.read(graphEditProvider).name, isNotNull);
      // The axis of the standard view stays above the editor.
      expect(originOnScreen(tester).dy, lessThan(sheetTop(tester) - 8));
    });

    testWidgets('the editor keypad sits on the page background', (
      tester,
    ) async {
      setPhone(tester);
      await pumpGraph(tester);
      await tester.tap(find.text('Add function'));
      await pumpFrames(tester, n: 40);
      final area = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('graphEditKeypadArea')),
      );
      final colors = VxColors.of(tester.element(find.byType(GraphCanvas)));
      expect(area.color, colors.bg);
      expect(area.color, isNot(colors.surface1));
    });

    testWidgets('a tap next to the visibility dot toggles, not edits', (
      tester,
    ) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      final row = tester.getRect(find.byKey(const ValueKey('graphRow:f')));
      expect(row.height, greaterThanOrEqualTo(44));
      // In the left margin, 12 dp left of the dot.
      await tester.tapAt(Offset(row.left + 4, row.center.dy));
      await pumpFrames(tester);
      expect(
        container.read(workspaceProvider).functions['f']!.visible,
        isFalse,
      );
      expect(container.read(graphEditProvider).name, isNull);
      // Further right the row still opens the editor.
      await tester.tapAt(Offset(row.left + 120, row.center.dy));
      await pumpFrames(tester, n: 40);
      expect(container.read(graphEditProvider).name, 'f');
    });

    testWidgets('canvas buttons and the handle have 44 dp hit areas', (
      tester,
    ) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      final canvas = tester.getRect(find.byType(GraphCanvas));
      final handle = tester.getRect(
        find.byKey(const ValueKey('graphSheetHandle')),
      );
      expect(handle.width, canvas.width);
      // Pan first, then hit "Reset view" 3 dp outside its visible edge.
      await tester.dragFrom(
        Offset(canvas.center.dx, canvas.top + 120),
        const Offset(40, 40),
      );
      await pumpFrames(tester);
      expect(container.read(graphViewportProvider), isNotNull);
      final home = tester.getRect(find.byKey(const ValueKey('icon:home')));
      expect(home.width, lessThanOrEqualTo(36));
      await tester.tapAt(Offset(home.center.dx, home.center.dy + 21));
      await pumpFrames(tester);
      expect(container.read(graphViewportProvider), isNull);
    });
  });

  group('DEG + trigonometric function (concept 8.2)', () {
    testWidgets('standard x ∈ [−360°, 360°], grid in degrees', (tester) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      container.read(settingsProvider.notifier).setAngleMode(AngleMode.deg);
      container.read(workspaceProvider.notifier).defineFunction('f', sinX());
      await pumpFrames(tester);
      expect(container.read(graphStandardSpanProvider), 360);
      var view = liveViewport(tester);
      expect(view.xMin, closeTo(-360, 1e-6));
      expect(view.xMax, closeTo(360, 1e-6));
      // y scale as in the standard (±10 across the width): sin visible.
      expect(view.unitsPerPxY, closeTo(20 / 390, 1e-9));
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<GridPainter>()
          .first;
      expect(painter.degreesX, isTrue);
      expectOriginAboveSheet(tester);
      // RAD: back to [−10, 10] (concept 8.2, the viewport stays the same).
      container.read(settingsProvider.notifier).setAngleMode(AngleMode.rad);
      await pumpFrames(tester);
      expect(container.read(graphStandardSpanProvider), 10);
      view = liveViewport(tester);
      expect(view.xMin, closeTo(-10, 1e-6));
      expect(view.xMax, closeTo(10, 1e-6));
    });

    testWidgets('DEG without a trigonometric function stays at ±10', (
      tester,
    ) async {
      setPhone(tester);
      await pumpGraph(tester);
      final container = containerOf(tester);
      container.read(settingsProvider.notifier).setAngleMode(AngleMode.deg);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      expect(container.read(graphStandardSpanProvider), 10);
      expect(liveViewport(tester).xMax, closeTo(10, 1e-6));
    });
  });
}
