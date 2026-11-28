import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/gestures.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../model/viewport.dart';

/// What the canvas does for [GraphGestures]: the viewport the gestures
/// move, and everything that needs the curves, the selection or an
/// animation.
abstract interface class GraphGestureHost {
  /// Live viewport; gestures read and write it while they run.
  GraphViewport get viewport;
  set viewport(GraphViewport value);

  /// Canvas size (empty before the first layout).
  Size get canvasSize;

  /// Stops inertia and zoom animations: a new input takes over.
  void stopMotion();

  /// A touch or trackpad gesture begins.
  void gestureBegan();

  /// The gesture is over: the canvas snaps back from beyond the zoom
  /// limits or keeps the viewport.
  void gestureEnded();

  /// POI of the selected function under [position], if any.
  Poi? poiAt(Offset position);

  /// Name of the curve under [position], if any.
  String? curveAt(Offset position);

  /// Name of the selected function, if any.
  String? get selectedName;

  /// `true` once positions can be mapped to the plane (the canvas has a
  /// size).
  bool get canTrace;

  /// A drag that started on the curve [name] begins to trace it;
  /// [traceMoved] follows with the position.
  void traceBegan(String name);

  /// A long press on [name] at [position] (on [poi], if one was hit)
  /// begins to trace with the magnifier. Returns `false` if no trace can
  /// start there.
  bool traceBeganByLongPress(String name, Offset position, Poi? poi);

  /// The traced position moved to [position].
  void traceMoved(Offset position);

  /// The trace ends where it is.
  void traceEnded();

  /// A tap at [position]. Returns `true` if it hit a POI or a curve
  /// (the canvas selects it), `false` on empty space (the canvas clears
  /// the selection).
  bool tapped(Offset position);

  /// Zooms around [focal] with an animation: [divisor] > 1 zooms in
  /// (double tap), < 1 zooms out (two-finger tap).
  void zoomAt(Offset focal, double divisor);

  /// The finger left the canvas moving at [velocity] (px/s): inertia.
  void fling(Offset velocity);

  /// A pinch went beyond the zoom limit.
  void zoomLimitReached();
}

/// Viewport [v] on a canvas of [size], zoomed by [divX]/[divY] so that
/// the point under [focal] stays where it is.
GraphViewport zoomViewportAround(
  GraphViewport v,
  Size size,
  Offset focal,
  double divX,
  double divY,
) {
  if (size.isEmpty || divX <= 0 || divY <= 0) return v;
  final view = PlotViewport.fromGraph(v, size);
  final (worldX, worldY) = view.toWorld(focal);
  final ux = v.unitsPerPxX / divX;
  final uy = v.unitsPerPxY / divY;
  return GraphViewport(
    centerX: worldX - (focal.dx - size.width / 2) * ux,
    centerY: worldY + (focal.dy - size.height / 2) * uy,
    unitsPerPxX: ux,
    unitsPerPxY: uy,
  );
}

/// Gestures of the graph canvas (concept 8.2) as a state machine over
/// raw pointer events: pan with inertia, pinch (free or locked to one
/// axis), two-finger tap, tap and double tap, drag along a curve and
/// long press (trace), trackpad pan/zoom and the mouse wheel.
///
/// No widgets: the canvas forwards the events of its `Listener` and
/// implements [GraphGestureHost]. Time comes from the events
/// ([PointerEvent.timeStamp]); only the long press, which fires without
/// an event, runs on a [Timer].
final class GraphGestures {
  GraphGestures(this._host);

  final GraphGestureHost _host;

  /// A press that stays this long on a curve or POI starts the trace
  /// with the magnifier.
  static const Duration longPressDelay = Duration(milliseconds: 500);

  /// Longest gap between the two taps of a double tap, and longest
  /// duration of a two-finger tap.
  static const Duration tapTimeout = Duration(milliseconds: 300);

  /// Largest distance between the two taps of a double tap (dp).
  static const double doubleTapSlop = 24;

  /// Largest movement of the fingers during a two-finger tap (dp).
  static const double twoFingerTapSlop = 10;

  /// Slowest release that still starts inertia (px/s).
  static const double minFlingVelocity = 300;

  /// Smallest finger distance used for pinch ratios (dp).
  static const double minPinchSpan = 24;

  final Map<int, Offset> _pointers = {};
  int? _panPointer;
  Offset _panStart = Offset.zero;
  Offset _panLast = Offset.zero;
  bool _panPastSlop = false;
  VelocityTracker? _velocity;

  _Pinch? _pinch;
  GraphViewport? _trackpadStart;
  Offset _trackpadFocal = Offset.zero;
  bool _maybeTwoFingerTap = false;
  Duration? _twoDownTime;
  Offset _twoMid = Offset.zero;
  Offset _tapSlopAnchor = Offset.zero;

  Duration? _lastTapTime;
  Offset? _lastTapPos;

  bool _atLimit = false;
  bool _cancelling = false;

  bool _tracing = false;
  Offset _lastPointer = Offset.zero;

  /// Hit at pointer down (curve/POI).
  String? _downCurve;
  Poi? _downPoi;
  Timer? _longPressTimer;

  /// `true` while at least one finger is down.
  bool get active => _pointers.isNotEmpty;

  /// `true` while a drag or long press traces a curve.
  bool get tracing => _tracing;

  /// Last position of the finger that pans or traces.
  Offset get lastPointer => _lastPointer;

  /// The canvas has left the zoom limit behind (a gesture ended): the
  /// next pinch beyond it reports [GraphGestureHost.zoomLimitReached]
  /// again.
  void zoomLimitCleared() => _atLimit = false;

  /// Cancels the pending long press.
  void dispose() => _cancelLongPress();

  // ---- Touch ----

  void pointerDown(PointerDownEvent event) {
    _host.stopMotion();
    _cancelLongPress();
    _pointers[event.pointer] = event.localPosition;
    _lastPointer = event.localPosition;
    _host.gestureBegan();
    if (_pointers.length == 1) {
      _panPointer = event.pointer;
      _panStart = event.localPosition;
      _panLast = event.localPosition;
      _panPastSlop = false;
      _maybeTwoFingerTap = false;
      _velocity = VelocityTracker.withKind(event.kind);
      _velocity!.addPosition(event.timeStamp, event.localPosition);
      // Remember hits for tap/trace/long press (concept 8.2).
      _downPoi = _host.poiAt(event.localPosition);
      _downCurve = _downPoi == null
          ? _host.curveAt(event.localPosition)
          : _host.selectedName;
      if (_downPoi != null || _downCurve != null) {
        _longPressTimer = Timer(longPressDelay, _fireLongPress);
      }
    } else if (_pointers.length == 2 && _pinch == null) {
      // A second finger takes over: the running trace ends.
      _endTrace();
      final ids = _pointers.keys.toList();
      final a = _pointers[ids[0]]!;
      final b = _pointers[ids[1]]!;
      final dx = (b.dx - a.dx).abs();
      final dy = (b.dy - a.dy).abs();
      final angle = math.atan2(dy, dx) * 180 / math.pi;
      _pinch = _Pinch(
        first: ids[0],
        second: ids[1],
        lock: angle < 20
            ? _AxisLock.x
            : angle > 70
            ? _AxisLock.y
            : _AxisLock.free,
        startDx: dx,
        startDy: dy,
        startDist: (b - a).distance,
        startMid: (a + b) / 2,
        startViewport: _host.viewport,
      );
      _maybeTwoFingerTap = true;
      _twoDownTime = event.timeStamp;
      _twoMid = (a + b) / 2;
      _tapSlopAnchor = _twoMid;
      _panPointer = null;
    }
  }

  void pointerMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    final pinch = _pinch;
    if (pinch != null &&
        (event.pointer == pinch.first || event.pointer == pinch.second) &&
        _pointers.containsKey(pinch.first) &&
        _pointers.containsKey(pinch.second)) {
      _pinchMove(pinch);
    } else if (event.pointer == _panPointer && _pointers.length == 1) {
      _panMove(event);
    }
  }

  void _panMove(PointerMoveEvent event) {
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    _lastPointer = event.localPosition;
    if (_tracing) {
      _host.traceMoved(event.localPosition);
      _panLast = event.localPosition;
      return;
    }
    if (!_panPastSlop &&
        (event.localPosition - _panStart).distance > kTouchSlop) {
      _panPastSlop = true;
      _cancelLongPress();
      // Dragging from a curve: trace instead of pan (concept 8.2).
      final curve = _downCurve;
      if (curve != null && _host.canTrace) {
        _tracing = true;
        _host.traceBegan(curve);
        _host.traceMoved(event.localPosition);
        _panLast = event.localPosition;
        return;
      }
    }
    if (_panPastSlop) {
      final delta = event.localPosition - _panLast;
      final v = _host.viewport;
      _host.viewport = v.copyWith(
        centerX: v.centerX - delta.dx * v.unitsPerPxX,
        centerY: v.centerY + delta.dy * v.unitsPerPxY,
      );
    }
    _panLast = event.localPosition;
  }

  void _pinchMove(_Pinch pinch) {
    final a = _pointers[pinch.first]!;
    final b = _pointers[pinch.second]!;
    final mid = (a + b) / 2;
    final dist = (b - a).distance;
    if (_maybeTwoFingerTap) {
      final scaleChanged =
          (dist / pinch.startDist - 1).abs() > 0.03 || pinch.startDist < 1;
      if ((mid - _tapSlopAnchor).distance > twoFingerTapSlop || scaleChanged) {
        _maybeTwoFingerTap = false;
      } else {
        return;
      }
    }
    // Fingers never come closer than [minPinchSpan] for the ratio: with
    // an axis lock, turning the hand lets the projected distance shrink
    // to nothing, which would zoom out to the limit.
    final dx = math.max((b.dx - a.dx).abs(), minPinchSpan);
    final dy = math.max((b.dy - a.dy).abs(), minPinchSpan);
    final span = math.max(dist, minPinchSpan);
    final ratioX = dx / math.max(pinch.startDx, minPinchSpan);
    final ratioY = dy / math.max(pinch.startDy, minPinchSpan);
    final ratioFree = span / math.max(pinch.startDist, minPinchSpan);
    final (divX, divY) = switch (pinch.lock) {
      _AxisLock.x => (ratioX, 1.0),
      _AxisLock.y => (1.0, ratioY),
      _AxisLock.free => (ratioFree, ratioFree),
    };
    // The world point that was under the fingers at the start stays
    // under them: zoom around the start midpoint, then move it to the
    // current midpoint (two fingers moving together pan).
    final zoomed = zoomViewportAround(
      pinch.startViewport,
      _host.canvasSize,
      pinch.startMid,
      divX,
      divY,
    );
    final shift = mid - pinch.startMid;
    final raw = zoomed.copyWith(
      centerX: zoomed.centerX - shift.dx * zoomed.unitsPerPxX,
      centerY: zoomed.centerY + shift.dy * zoomed.unitsPerPxY,
    );
    final rubber = raw.copyWith(
      unitsPerPxX: _rubber(raw.unitsPerPxX),
      unitsPerPxY: _rubber(raw.unitsPerPxY),
    );
    final beyond =
        raw.unitsPerPxX < 1e-12 ||
        raw.unitsPerPxX > 1e12 ||
        raw.unitsPerPxY < 1e-12 ||
        raw.unitsPerPxY > 1e12;
    if (beyond && !_atLimit) {
      _host.zoomLimitReached();
      _atLimit = true;
    } else if (!beyond) {
      _atLimit = false;
    }
    _host.viewport = rubber;
  }

  /// The system took the pointer away (edge swipe, incoming call): the
  /// gesture ends without the effects of a release. A cancel is not a
  /// tap, a two-finger tap or the start of a fling.
  void pointerCancel(PointerCancelEvent event) {
    _cancelling = true;
    try {
      pointerUp(event);
    } finally {
      _cancelling = false;
    }
  }

  void pointerUp(PointerEvent event) {
    final wasPinch =
        _pinch != null &&
        (event.pointer == _pinch!.first || event.pointer == _pinch!.second);
    final wasPan = event.pointer == _panPointer;
    _pointers.remove(event.pointer);
    if (wasPinch) {
      _pinch = null;
      if (_pointers.length == 1) {
        // The remaining finger keeps panning (without a new slop gap).
        // A possible two-finger tap stays alive until the second
        // finger follows or the slop breaks.
        _panPointer = _pointers.keys.single;
        _panStart = _pointers.values.single;
        _panLast = _pointers.values.single;
        _panPastSlop = true;
        _tapSlopAnchor = _pointers.values.single;
        _velocity = VelocityTracker.withKind(event.kind);
        _velocity!.addPosition(event.timeStamp, _pointers.values.single);
      } else {
        // A third finger or similar: the gesture collapses.
        _maybeTwoFingerTap = false;
        if (_pointers.isEmpty) _host.gestureEnded();
      }
      return;
    }
    if (wasPan) _panPointer = null;
    if (_pointers.isNotEmpty) return;
    _cancelLongPress();
    if (_tracing) {
      _endTrace();
      _host.gestureEnded();
      return;
    }
    if (_cancelling) {
      _maybeTwoFingerTap = false;
      _host.gestureEnded();
      return;
    }
    final twoDown = _twoDownTime;
    if (_maybeTwoFingerTap &&
        twoDown != null &&
        event.timeStamp - twoDown < tapTimeout &&
        (_panLast - _tapSlopAnchor).distance <= twoFingerTapSlop) {
      _maybeTwoFingerTap = false;
      _host.zoomAt(_twoMid, 0.5);
      return;
    }
    _maybeTwoFingerTap = false;
    if (wasPan && !_panPastSlop) {
      _tap(event.localPosition, event.timeStamp);
      return;
    }
    if (wasPan && _panPastSlop) {
      final velocity = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
      if (velocity.distance >= minFlingVelocity) {
        _host.fling(velocity);
        return;
      }
    }
    _host.gestureEnded();
  }

  /// A tap on a POI or curve selects (the canvas does that); two taps on
  /// empty space close together in time and place zoom in.
  void _tap(Offset position, Duration time) {
    if (_host.tapped(position)) {
      _lastTapTime = null;
      _lastTapPos = null;
      _host.gestureEnded();
      return;
    }
    final lastTime = _lastTapTime;
    final lastPos = _lastTapPos;
    if (lastTime != null &&
        lastPos != null &&
        time - lastTime < tapTimeout &&
        (position - lastPos).distance < doubleTapSlop) {
      _lastTapTime = null;
      _lastTapPos = null;
      _host.zoomAt(position, 2);
      return;
    }
    _lastTapTime = time;
    _lastTapPos = position;
    _host.gestureEnded();
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  /// Long press on a curve/POI: the trace starts immediately with the
  /// magnifier.
  void _fireLongPress() {
    _longPressTimer = null;
    if (_panPastSlop || _pointers.length != 1) return;
    final name = _downCurve ?? _host.selectedName;
    if (name == null) return;
    _tracing = true;
    if (!_host.traceBeganByLongPress(name, _panStart, _downPoi)) {
      _tracing = false;
    }
  }

  void _endTrace() {
    if (!_tracing) return;
    _tracing = false;
    _host.traceEnded();
  }

  // ---- Mouse wheel and trackpad ----

  /// Mouse wheel: zoom around the pointer (one notch ≈ 10 %).
  void pointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || _pointers.isNotEmpty) return;
    final dy = event.scrollDelta.dy;
    final size = _host.canvasSize;
    if (dy == 0 || size.isEmpty) return;
    _host.stopMotion();
    final divisor = math.exp(-dy / 500).clamp(0.2, 5.0);
    final from = _host.viewport.clamped();
    _host.viewport = zoomViewportAround(
      from,
      size,
      event.localPosition,
      divisor,
      divisor,
    ).clamped();
    _host.gestureEnded();
  }

  /// Trackpad: two-finger scroll pans, pinch zooms around the pointer.
  void panZoomStart(PointerPanZoomStartEvent event) {
    _host.stopMotion();
    _host.gestureBegan();
    _trackpadStart = _host.viewport;
    _trackpadFocal = event.localPosition;
  }

  void panZoomUpdate(PointerPanZoomUpdateEvent event) {
    final start = _trackpadStart;
    if (start == null || !(event.scale > 0)) return;
    final zoomed = zoomViewportAround(
      start,
      _host.canvasSize,
      _trackpadFocal,
      event.scale,
      event.scale,
    ).clamped();
    _host.viewport = zoomed.copyWith(
      centerX: zoomed.centerX - event.pan.dx * zoomed.unitsPerPxX,
      centerY: zoomed.centerY + event.pan.dy * zoomed.unitsPerPxY,
    );
  }

  void panZoomEnd(PointerPanZoomEndEvent event) {
    if (_trackpadStart == null) return;
    _trackpadStart = null;
    _host.gestureEnded();
  }

  /// Rubber band: resistance (factor 0.25 in log space) beyond the limits.
  static double _rubber(double units) {
    const min = 1e-12, max = 1e12;
    if (units >= min && units <= max) return units;
    if (units <= 0 || !units.isFinite) return units.clamp(min, max);
    final logU = math.log(units);
    if (units < min) {
      return math.exp(math.log(min) + (logU - math.log(min)) * 0.25);
    }
    return math.exp(math.log(max) + (logU - math.log(max)) * 0.25);
  }
}

enum _AxisLock { x, y, free }

final class _Pinch {
  const _Pinch({
    required this.first,
    required this.second,
    required this.lock,
    required this.startDx,
    required this.startDy,
    required this.startDist,
    required this.startMid,
    required this.startViewport,
  });

  final int first;
  final int second;
  final _AxisLock lock;
  final double startDx;
  final double startDy;
  final double startDist;
  final Offset startMid;
  final GraphViewport startViewport;
}
