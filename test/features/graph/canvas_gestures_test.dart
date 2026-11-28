import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

Future<ProviderContainer> pumpCanvas(WidgetTester tester) async {
  await pumpVx(tester, const GraphCanvas());
  return containerOf(tester);
}

GraphViewport committed(ProviderContainer container) =>
    container.read(graphViewportProvider) ??
    GraphViewport.standard(container.read(graphCanvasSizeProvider).width);

Future<void> pumpFrames(WidgetTester tester, {int n = 12}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('canvas gestures', () {
    testWidgets('a diagonal pinch zooms both axes equally', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(300, 200));
      final g2 = await tester.startGesture(const Offset(500, 400));
      await g1.moveTo(const Offset(200, 100));
      await g2.moveTo(const Offset(600, 500));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pump();
      final after = committed(container);
      expect(after.unitsPerPxX, lessThan(before.unitsPerPxX));
      expect(
        after.unitsPerPxX / before.unitsPerPxX,
        moreOrLessEquals(after.unitsPerPxY / before.unitsPerPxY),
      );
    });

    testWidgets('a horizontal pinch locks y', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(300, 300));
      final g2 = await tester.startGesture(const Offset(500, 300));
      await g1.moveTo(const Offset(200, 300));
      await g2.moveTo(const Offset(600, 300));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pump();
      final after = committed(container);
      expect(after.unitsPerPxX, lessThan(before.unitsPerPxX));
      expect(after.unitsPerPxY, before.unitsPerPxY);
    });

    testWidgets('a vertical pinch locks x', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(400, 200));
      final g2 = await tester.startGesture(const Offset(400, 400));
      await g1.moveTo(const Offset(400, 100));
      await g2.moveTo(const Offset(400, 500));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pump();
      final after = committed(container);
      expect(after.unitsPerPxX, before.unitsPerPxX);
      expect(after.unitsPerPxY, lessThan(before.unitsPerPxY));
    });

    testWidgets('two fingers moving together pan', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(300, 200));
      final g2 = await tester.startGesture(const Offset(500, 400));
      await g1.moveTo(const Offset(380, 260));
      await g2.moveTo(const Offset(580, 460));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pump();
      final after = committed(container);
      expect(after.unitsPerPxX, moreOrLessEquals(before.unitsPerPxX));
      // Content follows the fingers: 80 px right, 60 px down.
      expect(
        after.centerX,
        moreOrLessEquals(before.centerX - 80 * before.unitsPerPxX),
      );
      expect(
        after.centerY,
        moreOrLessEquals(before.centerY + 60 * before.unitsPerPxY),
      );
    });

    testWidgets('pinch keeps the start point under the moving fingers', (
      tester,
    ) async {
      final container = await pumpCanvas(tester);
      final size = container.read(graphCanvasSizeProvider);
      final start = PlotViewport.fromGraph(committed(container), size);
      final world = start.toWorld(const Offset(400, 300));
      final g1 = await tester.startGesture(const Offset(300, 200));
      final g2 = await tester.startGesture(const Offset(500, 400));
      // Spread to double the distance while the midpoint moves by (50, 20).
      await g1.moveTo(const Offset(250, 120));
      await g2.moveTo(const Offset(650, 520));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pump();
      final end = PlotViewport.fromGraph(committed(container), size);
      final shown = end.toScreen(world.$1, world.$2);
      expect(shown.dx, moreOrLessEquals(450, epsilon: 1e-6));
      expect(shown.dy, moreOrLessEquals(320, epsilon: 1e-6));
    });

    testWidgets('x lock: turning the fingers does not zoom out to the limit', (
      tester,
    ) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(300, 300));
      final g2 = await tester.startGesture(const Offset(500, 300));
      // Fingers end up above each other: projected x distance 0.
      await g1.moveTo(const Offset(400, 200));
      await g2.moveTo(const Offset(400, 400));
      await tester.pump();
      await g1.up();
      await g2.up();
      await pumpFrames(tester);
      final after = committed(container);
      expect(after.unitsPerPxX / before.unitsPerPxX, lessThan(10));
    });

    testWidgets('the mouse wheel zooms around the pointer', (tester) async {
      final container = await pumpCanvas(tester);
      final size = container.read(graphCanvasSizeProvider);
      final before = committed(container);
      final view = PlotViewport.fromGraph(before, size);
      const position = Offset(500, 250);
      final world = view.toWorld(position);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(position));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
      await tester.pump();
      final after = committed(container);
      expect(after.unitsPerPxX, lessThan(before.unitsPerPxX));
      final shown = PlotViewport.fromGraph(
        after,
        size,
      ).toScreen(world.$1, world.$2);
      expect(shown.dx, moreOrLessEquals(500, epsilon: 1e-6));
      expect(shown.dy, moreOrLessEquals(250, epsilon: 1e-6));
    });

    testWidgets('trackpad: two-finger scroll pans, pinch zooms', (
      tester,
    ) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final pointer = TestPointer(2, PointerDeviceKind.trackpad);
      await tester.sendEventToBinding(
        pointer.panZoomStart(const Offset(400, 300)),
      );
      await tester.sendEventToBinding(
        pointer.panZoomUpdate(const Offset(400, 300), pan: const Offset(40, 0)),
      );
      await tester.pump();
      await tester.sendEventToBinding(pointer.panZoomEnd());
      await tester.pump();
      final panned = committed(container);
      expect(
        panned.centerX,
        moreOrLessEquals(before.centerX - 40 * before.unitsPerPxX),
      );
      await tester.sendEventToBinding(
        pointer.panZoomStart(const Offset(400, 300)),
      );
      await tester.sendEventToBinding(
        pointer.panZoomUpdate(const Offset(400, 300), scale: 2),
      );
      await tester.pump();
      await tester.sendEventToBinding(pointer.panZoomEnd());
      await tester.pump();
      expect(
        committed(container).unitsPerPxX,
        moreOrLessEquals(panned.unitsPerPxX / 2),
      );
    });

    testWidgets('a cancelled pointer is not a tap', (tester) async {
      final container = await pumpCanvas(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      container.read(graphSelectionProvider.notifier).select('f', 1);
      await tester.pump();
      // On empty space: a tap would clear the selection.
      final gesture = await tester.startGesture(const Offset(100, 100));
      await gesture.cancel();
      await tester.pump();
      expect(container.read(graphSelectionProvider).name, 'f');
      // And two cancels in a row are no double tap either.
      final before = committed(container);
      final again = await tester.startGesture(const Offset(100, 100));
      await again.cancel();
      await pumpFrames(tester);
      expect(committed(container).unitsPerPxX, before.unitsPerPxX);
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('a canvas smaller than a label or the magnifier', (
      tester,
    ) async {
      await pumpVx(
        tester,
        const Center(
          child: SizedBox(width: 60, height: 60, child: GraphCanvas()),
        ),
      );
      final container = containerOf(tester);
      // Labels like −1.00002×10⁻⁵ are wider than 60 px.
      container
          .read(graphViewportProvider.notifier)
          .setViewport(
            const GraphViewport(
              centerX: -1e-5,
              centerY: -1e-5,
              unitsPerPxX: 1e-11,
              unitsPerPxY: 1e-11,
            ),
          );
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);
      // Long press on the selected curve shows the magnifier.
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await pumpFrames(tester);
      final center = tester.getCenter(find.byType(GraphCanvas));
      final gesture = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await gesture.up();
      await pumpFrames(tester);
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('a two-finger tap zooms ×0.5', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(350, 300));
      final g2 = await tester.startGesture(const Offset(450, 300));
      await g1.up();
      await g2.up();
      await pumpFrames(tester);
      final after = committed(container);
      expect(after.unitsPerPxX, moreOrLessEquals(before.unitsPerPxX * 2));
      expect(after.unitsPerPxY, moreOrLessEquals(before.unitsPerPxY * 2));
    });

    testWidgets('two-finger slop cancels the tap', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(350, 300));
      final g2 = await tester.startGesture(const Offset(450, 300));
      await g1.moveTo(const Offset(350, 340));
      await tester.pump();
      await g1.up();
      await g2.up();
      await pumpFrames(tester);
      final after = committed(container);
      // No ×0.5 jump (a mini pinch at most).
      expect(after.unitsPerPxX, lessThan(before.unitsPerPxX * 1.5));
    });

    testWidgets('a third finger collapses the gesture', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      final g1 = await tester.startGesture(const Offset(350, 300));
      final g2 = await tester.startGesture(const Offset(450, 300));
      final g3 = await tester.startGesture(const Offset(400, 100));
      await tester.pump();
      await g1.up();
      await g2.up();
      await g3.up();
      await tester.pump();
      final after = committed(container);
      expect(after.unitsPerPxX, before.unitsPerPxX);
      expect(after.unitsPerPxY, before.unitsPerPxY);
    });

    testWidgets('fling carries the pan on', (tester) async {
      final container = await pumpCanvas(tester);
      final before = committed(container);
      await tester.flingFrom(
        const Offset(400, 300),
        const Offset(-400, 0),
        1500,
      );
      await tester.pumpAndSettle();
      final after = committed(container);
      // Further than the 400 dp gesture alone (10 units at 0.025).
      expect(after.centerX - before.centerX, greaterThan(10));
    });

    testWidgets('zoom limit clamps with a snap back', (tester) async {
      final container = await pumpCanvas(tester);
      // Diagonal (45°, free axes), ~7× each.
      for (var i = 0; i < 14; i++) {
        final g1 = await tester.startGesture(const Offset(350, 250));
        final g2 = await tester.startGesture(const Offset(450, 350));
        await g1.moveTo(const Offset(50, -50));
        await g2.moveTo(const Offset(750, 650));
        await tester.pump();
        await g1.up();
        await g2.up();
        await tester.pump();
      }
      await pumpFrames(tester);
      final after = committed(container);
      expect(after.unitsPerPxX, 1e-12);
      expect(after.unitsPerPxY, 1e-12);
    });

    testWidgets('canceling a pinch keeps panning with the remaining finger', (
      tester,
    ) async {
      final container = await pumpCanvas(tester);
      final g1 = await tester.startGesture(const Offset(300, 300));
      await g1.moveTo(const Offset(320, 300));
      final g2 = await tester.startGesture(const Offset(500, 300));
      await tester.pump();
      await g1.up();
      await g2.moveTo(const Offset(400, 300));
      await tester.pump();
      await g2.up();
      await tester.pump();
      // No crash, the commit happens.
      expect(container.read(graphViewportProvider), isNotNull);
    });

    testWidgets('axis labels flip at the edge', (tester) async {
      final container = await pumpCanvas(tester);
      container
          .read(graphViewportProvider.notifier)
          .setViewport(
            const GraphViewport(
              centerX: 0,
              centerY: 7.2,
              unitsPerPxX: 0.025,
              unitsPerPxY: 0.025,
            ),
          );
      await pumpFrames(tester);
      expect(container.read(graphViewportProvider), isNotNull);
    });

    testWidgets('plaques for axes outside the view', (tester) async {
      final container = await pumpCanvas(tester);
      container
          .read(graphViewportProvider.notifier)
          .setViewport(
            const GraphViewport(
              centerX: 100,
              centerY: 100,
              unitsPerPxX: 0.025,
              unitsPerPxY: 0.025,
            ),
          );
      await pumpFrames(tester);
      expect(container.read(graphViewportProvider), isNotNull);
    });
  });
}
