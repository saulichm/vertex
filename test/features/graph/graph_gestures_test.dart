import 'dart:ui' show Size;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/graph/graph_gestures.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex_math/vertex_math.dart';

/// Canvas stand-in: records what the gestures ask for.
final class _Host implements GraphGestureHost {
  @override
  GraphViewport viewport = const GraphViewport(
    centerX: 0,
    centerY: 0,
    unitsPerPxX: 0.05,
    unitsPerPxY: 0.05,
  );

  @override
  Size canvasSize = const Size(400, 400);

  /// Curve and POI that every position hits (`null`: nothing there).
  String? curve;
  Poi? poi;

  @override
  String? selectedName;

  @override
  bool canTrace = true;

  /// Result of [tapped]: `true` = the tap hit a curve or POI.
  bool tapHits = false;

  /// Result of [traceBeganByLongPress].
  bool longPressTraces = true;

  final List<String> log = [];
  Offset? zoomFocal;
  double? zoomDivisor;
  Offset? flingVelocity;

  @override
  void stopMotion() => log.add('stopMotion');

  @override
  void gestureBegan() => log.add('began');

  @override
  void gestureEnded() => log.add('ended');

  @override
  Poi? poiAt(Offset position) => poi;

  @override
  String? curveAt(Offset position) => curve;

  @override
  void traceBegan(String name) => log.add('trace:$name');

  @override
  bool traceBeganByLongPress(String name, Offset position, Poi? poi) {
    log.add('longPress:$name');
    return longPressTraces;
  }

  @override
  void traceMoved(Offset position) => log.add('traceMoved');

  @override
  void traceEnded() => log.add('traceEnded');

  @override
  bool tapped(Offset position) {
    log.add('tap');
    return tapHits;
  }

  @override
  void zoomAt(Offset focal, double divisor) {
    log.add('zoom');
    zoomFocal = focal;
    zoomDivisor = divisor;
  }

  @override
  void fling(Offset velocity) {
    log.add('fling');
    flingVelocity = velocity;
  }

  @override
  void zoomLimitReached() => log.add('limit');
}

Duration ms(int value) => Duration(milliseconds: value);

PointerDownEvent down(int pointer, Offset at, {int time = 0}) =>
    PointerDownEvent(pointer: pointer, position: at, timeStamp: ms(time));

PointerMoveEvent move(int pointer, Offset to, {int time = 0}) =>
    PointerMoveEvent(pointer: pointer, position: to, timeStamp: ms(time));

PointerUpEvent up(int pointer, Offset at, {int time = 0}) =>
    PointerUpEvent(pointer: pointer, position: at, timeStamp: ms(time));

void main() {
  late _Host host;
  late GraphGestures gestures;

  setUp(() {
    host = _Host();
    gestures = GraphGestures(host);
    addTearDown(gestures.dispose);
  });

  /// A tap (down and up at [at]) that ends at [time].
  void tap(Offset at, {required int time}) {
    gestures.pointerDown(down(1, at, time: time - 50));
    gestures.pointerUp(up(1, at, time: time));
  }

  group('tap and double tap', () {
    testWidgets('a tap is handed to the canvas and ends the gesture', (
      tester,
    ) async {
      tap(const Offset(100, 100), time: 50);
      expect(host.log, ['stopMotion', 'began', 'tap', 'ended']);
      expect(gestures.active, isFalse);
    });

    testWidgets('a second tap on empty space within the timeout zooms in', (
      tester,
    ) async {
      tap(const Offset(100, 100), time: 1000);
      tap(const Offset(110, 105), time: 1299);
      expect(host.log.where((e) => e == 'zoom'), hasLength(1));
      expect(host.zoomFocal, const Offset(110, 105));
      expect(host.zoomDivisor, 2);
      // The zoom animation ends the gesture, not the tap.
      expect(host.log.last, 'zoom');
    });

    testWidgets('at the timeout it is a new first tap', (tester) async {
      tap(const Offset(100, 100), time: 1000);
      tap(const Offset(100, 100), time: 1300);
      expect(host.log, isNot(contains('zoom')));
      // It counts as the first tap of the next pair.
      tap(const Offset(100, 100), time: 1500);
      expect(host.log.where((e) => e == 'zoom'), hasLength(1));
    });

    testWidgets('a third tap does not zoom again', (tester) async {
      tap(const Offset(100, 100), time: 1000);
      tap(const Offset(100, 100), time: 1100);
      tap(const Offset(100, 100), time: 1200);
      expect(host.log.where((e) => e == 'zoom'), hasLength(1));
    });

    testWidgets('two taps far apart do not zoom', (tester) async {
      tap(const Offset(100, 100), time: 1000);
      tap(const Offset(100 + GraphGestures.doubleTapSlop, 100), time: 1100);
      expect(host.log, isNot(contains('zoom')));
    });

    testWidgets('a tap that hits a curve does not count towards a double tap', (
      tester,
    ) async {
      host.tapHits = true;
      tap(const Offset(100, 100), time: 1000);
      host.tapHits = false;
      tap(const Offset(100, 100), time: 1100);
      expect(host.log, isNot(contains('zoom')));
      tap(const Offset(100, 100), time: 1200);
      expect(host.log, contains('zoom'));
    });

    testWidgets('a cancelled touch is not a tap', (tester) async {
      gestures.pointerDown(down(1, const Offset(100, 100)));
      gestures.pointerCancel(
        const PointerCancelEvent(pointer: 1, position: Offset(100, 100)),
      );
      expect(host.log, ['stopMotion', 'began', 'ended']);
    });
  });

  group('two-finger tap', () {
    void twoFingers({required int downAt, required int upAt, Offset? moveTo}) {
      gestures.pointerDown(down(1, const Offset(100, 200), time: downAt - 20));
      gestures.pointerDown(down(2, const Offset(200, 200), time: downAt));
      if (moveTo != null) {
        gestures.pointerMove(move(2, moveTo, time: downAt + 10));
      }
      gestures.pointerUp(up(1, const Offset(100, 200), time: upAt - 5));
      gestures.pointerUp(up(2, moveTo ?? const Offset(200, 200), time: upAt));
    }

    testWidgets('zooms out around the middle of the fingers', (tester) async {
      twoFingers(downAt: 1000, upAt: 1299);
      expect(host.log.where((e) => e == 'zoom'), hasLength(1));
      expect(host.zoomFocal, const Offset(150, 200));
      expect(host.zoomDivisor, 0.5);
    });

    testWidgets('fingers that rest too long do not zoom', (tester) async {
      twoFingers(downAt: 1000, upAt: 1300);
      expect(host.log, isNot(contains('zoom')));
      expect(host.log.last, 'ended');
    });

    testWidgets('fingers that move apart pinch instead', (tester) async {
      final before = host.viewport;
      twoFingers(downAt: 1000, upAt: 1100, moveTo: const Offset(300, 200));
      expect(host.log, isNot(contains('zoom')));
      expect(host.viewport, isNot(before));
    });
  });

  // Time is the fake clock of the test; a test that ends with the long
  // press still scheduled fails (pending timer).
  group('long press', () {
    testWidgets('on a curve the trace starts after the delay', (tester) async {
      host.curve = 'f';
      gestures.pointerDown(down(1, const Offset(100, 100)));
      await tester.pump(GraphGestures.longPressDelay - ms(1));
      expect(host.log, isNot(contains('longPress:f')));
      expect(gestures.tracing, isFalse);
      await tester.pump(ms(1));
      expect(host.log, contains('longPress:f'));
      expect(gestures.tracing, isTrue);
      // Moving traces, releasing ends the trace and the gesture.
      gestures.pointerMove(move(1, const Offset(130, 100), time: 600));
      gestures.pointerUp(up(1, const Offset(130, 100), time: 700));
      expect(host.log.sublist(host.log.indexOf('longPress:f')), [
        'longPress:f',
        'traceMoved',
        'traceEnded',
        'ended',
      ]);
      expect(gestures.tracing, isFalse);
    });

    testWidgets('on a POI it traces the selected function', (tester) async {
      host
        ..poi = const Poi(type: PoiType.zero, x: 1, y: 0)
        ..selectedName = 'g';
      gestures.pointerDown(down(1, const Offset(100, 100)));
      await tester.pump(GraphGestures.longPressDelay);
      expect(host.log, contains('longPress:g'));
    });

    testWidgets('on empty space nothing is scheduled', (tester) async {
      gestures.pointerDown(down(1, const Offset(100, 100)));
      await tester.pump(GraphGestures.longPressDelay);
      expect(gestures.tracing, isFalse);
    });

    testWidgets('a release before the delay is a tap', (tester) async {
      host.curve = 'f';
      gestures.pointerDown(down(1, const Offset(100, 100)));
      await tester.pump(ms(200));
      gestures.pointerUp(up(1, const Offset(100, 100), time: 200));
      await tester.pump(GraphGestures.longPressDelay);
      expect(host.log, contains('tap'));
      expect(host.log, isNot(contains('longPress:f')));
    });

    testWidgets('a second finger before the delay cancels it', (tester) async {
      host.curve = 'f';
      gestures.pointerDown(down(1, const Offset(100, 100)));
      await tester.pump(ms(200));
      gestures.pointerDown(down(2, const Offset(200, 100), time: 200));
      await tester.pump(GraphGestures.longPressDelay);
      expect(host.log, isNot(contains('longPress:f')));
    });

    testWidgets('if the canvas cannot trace there, the press stays a press', (
      tester,
    ) async {
      host
        ..curve = 'f'
        ..longPressTraces = false;
      gestures.pointerDown(down(1, const Offset(100, 100)));
      await tester.pump(GraphGestures.longPressDelay);
      expect(gestures.tracing, isFalse);
    });

    testWidgets('dispose cancels the pending long press', (tester) async {
      host.curve = 'f';
      gestures.pointerDown(down(1, const Offset(100, 100)));
      gestures.dispose();
      await tester.pump(GraphGestures.longPressDelay);
      expect(host.log, isNot(contains('longPress:f')));
    });
  });

  group('pan and fling', () {
    testWidgets('a drag beyond the slop moves the viewport with the finger', (
      tester,
    ) async {
      gestures.pointerDown(down(1, const Offset(100, 100)));
      // Within the slop nothing moves.
      gestures.pointerMove(move(1, const Offset(105, 100), time: 10));
      expect(host.viewport.centerX, 0);
      gestures.pointerMove(move(1, const Offset(140, 100), time: 20));
      gestures.pointerMove(move(1, const Offset(160, 80), time: 30));
      // 20 px right and 20 px up after the slop was passed at (140, 100).
      expect(host.viewport.centerX, closeTo(-(160 - 105) * 0.05, 1e-9));
      expect(host.viewport.centerY, closeTo(-20 * 0.05, 1e-9));
      expect(host.viewport.unitsPerPxX, 0.05);
    });

    testWidgets('a slow release ends the gesture', (tester) async {
      gestures.pointerDown(down(1, const Offset(100, 100)));
      gestures.pointerMove(move(1, const Offset(140, 100), time: 500));
      gestures.pointerMove(move(1, const Offset(141, 100), time: 1000));
      gestures.pointerUp(up(1, const Offset(141, 100), time: 1500));
      expect(host.log, isNot(contains('fling')));
      expect(host.log.last, 'ended');
    });

    testWidgets('a fast release hands the velocity to the canvas', (
      tester,
    ) async {
      gestures.pointerDown(down(1, const Offset(100, 100)));
      for (var i = 1; i <= 6; i++) {
        gestures.pointerMove(
          move(1, Offset(100 + 30.0 * i, 100), time: 10 * i),
        );
      }
      gestures.pointerUp(up(1, const Offset(280, 100), time: 60));
      expect(host.log.last, 'fling');
      expect(
        host.flingVelocity!.dx,
        greaterThan(GraphGestures.minFlingVelocity),
      );
      expect(host.flingVelocity!.dy.abs(), lessThan(1));
    });

    testWidgets('a drag that starts on a curve traces instead of panning', (
      tester,
    ) async {
      host.curve = 'f';
      final before = host.viewport;
      gestures.pointerDown(down(1, const Offset(100, 100)));
      gestures.pointerMove(move(1, const Offset(140, 100), time: 20));
      gestures.pointerMove(move(1, const Offset(160, 100), time: 30));
      expect(gestures.tracing, isTrue);
      expect(gestures.lastPointer, const Offset(160, 100));
      expect(host.viewport, before);
      gestures.pointerUp(up(1, const Offset(160, 100), time: 40));
      expect(host.log, [
        'stopMotion',
        'began',
        'trace:f',
        'traceMoved',
        'traceMoved',
        'traceEnded',
        'ended',
      ]);
    });

    testWidgets('without a size the drag from a curve pans', (tester) async {
      host
        ..curve = 'f'
        ..canTrace = false;
      gestures.pointerDown(down(1, const Offset(100, 100)));
      gestures.pointerMove(move(1, const Offset(140, 100), time: 20));
      expect(gestures.tracing, isFalse);
      expect(host.log, isNot(contains('trace:f')));
    });
  });

  group('pinch', () {
    /// Fingers start at [a]/[b]; the second one moves to [to].
    void pinch(Offset a, Offset b, Offset to) {
      gestures.pointerDown(down(1, a));
      gestures.pointerDown(down(2, b, time: 10));
      gestures.pointerMove(move(2, to, time: 400));
    }

    testWidgets('diagonal fingers zoom both axes around their middle', (
      tester,
    ) async {
      pinch(
        const Offset(150, 150),
        const Offset(250, 250),
        const Offset(350, 350),
      );
      // Twice the distance: half the units per pixel.
      expect(host.viewport.unitsPerPxX, closeTo(0.025, 1e-9));
      expect(host.viewport.unitsPerPxY, closeTo(0.025, 1e-9));
    });

    testWidgets('fingers side by side only zoom x', (tester) async {
      pinch(
        const Offset(100, 200),
        const Offset(200, 200),
        const Offset(300, 200),
      );
      expect(host.viewport.unitsPerPxX, closeTo(0.025, 1e-9));
      expect(host.viewport.unitsPerPxY, 0.05);
    });

    testWidgets('fingers above each other only zoom y', (tester) async {
      pinch(
        const Offset(200, 100),
        const Offset(200, 200),
        const Offset(200, 300),
      );
      expect(host.viewport.unitsPerPxX, 0.05);
      expect(host.viewport.unitsPerPxY, closeTo(0.025, 1e-9));
    });

    testWidgets('beyond the zoom limit the canvas is told once and the scale '
        'resists', (tester) async {
      host.viewport = const GraphViewport(
        centerX: 0,
        centerY: 0,
        unitsPerPxX: 2e-12,
        unitsPerPxY: 2e-12,
      );
      gestures.pointerDown(down(1, const Offset(180, 180)));
      gestures.pointerDown(down(2, const Offset(220, 220), time: 10));
      gestures.pointerMove(move(2, const Offset(380, 380), time: 400));
      gestures.pointerMove(move(2, const Offset(390, 390), time: 410));
      expect(host.log.where((e) => e == 'limit'), hasLength(1));
      // Past the limit, but less than the fingers ask for.
      expect(host.viewport.unitsPerPxX, lessThan(1e-12));
      expect(host.viewport.unitsPerPxX, greaterThan(2e-12 / 5.25));
      // Once the canvas has snapped back, the limit is reported again.
      gestures.zoomLimitCleared();
      gestures.pointerMove(move(2, const Offset(395, 395), time: 420));
      expect(host.log.where((e) => e == 'limit'), hasLength(2));
    });

    testWidgets('when one finger lifts, the other one pans on without a tap', (
      tester,
    ) async {
      pinch(
        const Offset(150, 150),
        const Offset(250, 250),
        const Offset(350, 350),
      );
      gestures.pointerUp(up(2, const Offset(350, 350), time: 500));
      final centerX = host.viewport.centerX;
      gestures.pointerMove(move(1, const Offset(170, 150), time: 510));
      expect(host.viewport.centerX, closeTo(centerX - 20 * 0.025, 1e-9));
      gestures.pointerUp(up(1, const Offset(170, 150), time: 1500));
      expect(host.log, isNot(contains('tap')));
      expect(host.log.last, 'ended');
    });
  });

  group('mouse wheel and trackpad', () {
    testWidgets('the wheel zooms around the pointer without a touch gesture', (
      tester,
    ) async {
      const pointer = Offset(300, 100);
      final before = PlotViewport.fromGraph(
        host.viewport,
        host.canvasSize,
      ).toWorld(pointer);
      gestures.pointerSignal(
        const PointerScrollEvent(
          position: pointer,
          scrollDelta: Offset(0, -100),
        ),
      );
      expect(host.log, ['stopMotion', 'ended']);
      expect(host.viewport.unitsPerPxX, lessThan(0.05));
      final after = PlotViewport.fromGraph(
        host.viewport,
        host.canvasSize,
      ).toWorld(pointer);
      expect(after.$1, closeTo(before.$1, 1e-9));
      expect(after.$2, closeTo(before.$2, 1e-9));
    });

    testWidgets('the wheel is ignored while a finger is down', (tester) async {
      gestures.pointerDown(down(1, const Offset(100, 100)));
      final before = host.viewport;
      gestures.pointerSignal(
        const PointerScrollEvent(
          position: Offset(300, 100),
          scrollDelta: Offset(0, -100),
        ),
      );
      expect(host.viewport, before);
    });

    testWidgets('the trackpad pans and zooms from where it started', (
      tester,
    ) async {
      gestures.panZoomStart(
        const PointerPanZoomStartEvent(position: Offset(200, 200)),
      );
      gestures.panZoomUpdate(
        const PointerPanZoomUpdateEvent(
          position: Offset(200, 200),
          pan: Offset(40, 0),
          scale: 2,
        ),
      );
      // Zoomed around the canvas middle, then moved by 40 px.
      expect(host.viewport.unitsPerPxX, closeTo(0.025, 1e-9));
      expect(host.viewport.centerX, closeTo(-40 * 0.025, 1e-9));
      gestures.panZoomEnd(const PointerPanZoomEndEvent());
      expect(host.log, ['stopMotion', 'began', 'ended']);
      // An end without a start does nothing.
      gestures.panZoomEnd(const PointerPanZoomEndEvent());
      expect(host.log, ['stopMotion', 'began', 'ended']);
    });
  });

  group('zoomViewportAround', () {
    const viewport = GraphViewport(
      centerX: 1,
      centerY: -2,
      unitsPerPxX: 0.05,
      unitsPerPxY: 0.1,
    );
    const size = Size(400, 300);

    testWidgets('keeps the point under the focal position', (tester) async {
      const focal = Offset(310, 40);
      final before = PlotViewport.fromGraph(viewport, size).toWorld(focal);
      final zoomed = zoomViewportAround(viewport, size, focal, 4, 0.5);
      final after = PlotViewport.fromGraph(zoomed, size).toWorld(focal);
      expect(zoomed.unitsPerPxX, closeTo(0.0125, 1e-12));
      expect(zoomed.unitsPerPxY, closeTo(0.2, 1e-12));
      expect(after.$1, closeTo(before.$1, 1e-9));
      expect(after.$2, closeTo(before.$2, 1e-9));
    });

    testWidgets('without a size or with a bad factor the viewport stays', (
      tester,
    ) async {
      expect(
        zoomViewportAround(viewport, Size.zero, Offset.zero, 2, 2),
        viewport,
      );
      expect(zoomViewportAround(viewport, size, Offset.zero, 0, 2), viewport);
    });
  });
}
