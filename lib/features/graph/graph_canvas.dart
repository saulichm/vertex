import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/breakpoints.dart';
import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/motion.dart';
import '../../design/region.dart';
import '../../graph_render/curves_painter.dart';
import '../../graph_render/graph_controller.dart';
import '../../graph_render/grid.dart';
import '../../graph_render/grid_painter.dart';
import '../../graph_render/overlay_painter.dart';
import '../../l10n/src/app_localizations.dart';
import '../../model/viewport.dart';
import '../../state/analysis.dart';
import '../../state/graph.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';
import 'graph_gestures.dart';
import 'graph_summary.dart';
import 'point_card.dart';

/// Canvas: grid and curve layers plus gestures (concept 8.2, 10.8).
///
/// Gestures ([GraphGestures]) write to a local `ValueNotifier` (60 fps
/// capable without widget rebuilds); only at the end of the gesture is
/// the result committed to [graphViewportProvider]. External provider
/// changes (⌂, custom range) are applied with an animation.
class GraphCanvas extends ConsumerStatefulWidget {
  const GraphCanvas({
    super.key,
    this.obscuredBottomFor,
    this.controlsSize = Size.zero,
  });

  /// Area at the top right occupied by buttons above the canvas
  /// (including margin). The point card avoids it.
  final Size controlsSize;

  /// Height obscured at the bottom per canvas size (resting height of
  /// the function list sheet in portrait); the standard viewport centers
  /// the origin in the visible range above it. `null` = 0.
  final double Function(Size size)? obscuredBottomFor;

  @override
  ConsumerState<GraphCanvas> createState() => _GraphCanvasState();
}

class _GraphCanvasState extends ConsumerState<GraphCanvas>
    with TickerProviderStateMixin
    implements GraphGestureHost {
  late final GraphCanvasController _controller;
  late final GraphGestures _gestures;
  late final AnimationController _fade;
  late final AnimationController _zoom;
  Ticker? _flingTicker;

  /// POI appearance (concept 9.9): birth time per POI in ms on the
  /// virtual clock [_poiNowMs] (ticker elapsed, deterministic under
  /// FakeAsync as well).
  double _poiNowMs = 0;
  Duration _poiLastElapsed = Duration.zero;
  final Map<Poi, double> _poiBorn = {};
  final ValueNotifier<double> _poiTick = ValueNotifier<double>(0);
  Ticker? _poiTicker;

  GraphViewport? _zoomFrom;
  GraphViewport? _zoomTo;
  bool _initialized = false;
  Size _layoutSize = Size.zero;
  Size _reportedSize = Size.zero;
  double _reportedObscured = 0;

  /// Standard viewport of the current size (concept 8.2, see
  /// [graphStandardViewportProvider]); taken over with the layout
  /// ([_applyFrame]) so the very first layout already knows it.
  GraphViewport _standard = GraphViewport.standard(0);

  /// x grid in degrees (DEG + trigonometric function, concept 8.5).
  bool _degreesX = false;
  double _lastStepX = 0;
  double _lastStepY = 0;

  /// Live trace x in world coordinates (only valid during trace
  /// gestures; otherwise the committed value from the provider applies).
  late final ValueNotifier<double?> _liveTraceX;

  /// Trace state while [GraphGestures.tracing]: name, snapped POI,
  /// magnifier and its focal point.
  String? _liveName;
  Poi? _livePoi;
  bool _magnify = false;
  Offset _magnifyFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _controller = GraphCanvasController();
    _gestures = GraphGestures(this);
    _liveTraceX = ValueNotifier<double?>(null);
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      value: 1,
    );
    _zoom = AnimationController(vsync: this, duration: VxMotion.emphasized)
      ..addListener(_onZoomTick);
    _controller.viewport.addListener(_onViewportLive);
  }

  @override
  void dispose() {
    _gestures.dispose();
    _poiTicker?.dispose();
    _poiTick.dispose();
    _flingTicker?.dispose();
    _zoom.dispose();
    _fade.dispose();
    _controller.viewport.removeListener(_onViewportLive);
    _controller.dispose();
    _liveTraceX.dispose();
    super.dispose();
  }

  void _onViewportLive() {
    // Grid step change → fade in new lines over 120 ms.
    final v = _controller.viewport.value;
    final stepX = _majorStepX(v.unitsPerPxX);
    final stepY = GridMath.majorStep(v.unitsPerPxY);
    if (_initialized && (stepX != _lastStepX || stepY != _lastStepY)) {
      _fade.forward(from: 0);
    }
    _lastStepX = stepX;
    _lastStepY = stepY;
  }

  double _majorStepX(double unitsPerPx) => _degreesX
      ? GridMath.majorStepDegrees(unitsPerPx)
      : GridMath.majorStep(unitsPerPx);

  // ---- Gestures (what [GraphGestures] asks of the canvas) ----

  @override
  GraphViewport get viewport => _controller.viewport.value;

  @override
  set viewport(GraphViewport value) => _controller.viewport.value = value;

  @override
  Size get canvasSize => _layoutSize;

  @override
  void stopMotion() => _stopActivities();

  @override
  void gestureBegan() => _controller.beginGesture();

  @override
  void gestureEnded() => _finishGesture();

  @override
  Poi? poiAt(Offset position) => _poiAt(position);

  @override
  String? curveAt(Offset position) =>
      _controller.hitTest(position, _curveTolerance);

  @override
  String? get selectedName => ref.read(graphSelectionProvider).name;

  @override
  bool get canTrace => _controller.currentViewport != null;

  @override
  void traceBegan(String name) => _liveName = name;

  @override
  bool traceBeganByLongPress(String name, Offset position, Poi? poi) {
    final view = _controller.currentViewport;
    if (view == null) return false;
    final (worldX, _) = view.toWorld(position);
    if (!worldX.isFinite) return false;
    _liveName = name;
    _magnify = true;
    _magnifyFocal = position;
    final snapped = poi ?? _snap(worldX);
    _livePoi = snapped;
    _liveTraceX.value = snapped?.x ?? worldX;
    VxHaptics.play(VxHaptic.medium);
    setState(() {});
    return true;
  }

  @override
  void traceMoved(Offset position) => _updateTrace(position);

  @override
  void traceEnded() => _commitTrace();

  @override
  bool tapped(Offset position) {
    // Tap on a POI: point card of the POI (the trace jumps there).
    final poi = _poiAt(position);
    if (poi != null) {
      final name = ref.read(graphSelectionProvider).name;
      if (name != null) {
        ref.read(graphSelectionProvider.notifier).select(name, poi.x, poi: poi);
        return true;
      }
    }
    // Tap on a curve: select the function, the trace starts at the tap.
    final curve = _controller.hitTest(position, _curveTolerance);
    final view = _controller.currentViewport;
    if (curve != null && view != null) {
      final (worldX, _) = view.toWorld(position);
      if (worldX.isFinite) {
        final snapped = _snap(worldX);
        ref
            .read(graphSelectionProvider.notifier)
            .select(curve, snapped?.x ?? worldX, poi: snapped);
        return true;
      }
    }
    // Tap on empty space: clear the selection.
    ref.read(graphSelectionProvider.notifier).clear();
    return false;
  }

  @override
  void zoomAt(Offset focal, double divisor) =>
      _animateZoomAt(focal, divisor, const Duration(milliseconds: 220));

  @override
  void fling(Offset velocity) => _startFling(velocity);

  @override
  void zoomLimitReached() => VxHaptics.play(VxHaptic.light);

  // ---- Trace and selection ----

  /// Curve tolerance for tap/trace start (concept 8.2: 16 dp).
  static const double _curveTolerance = 16;

  /// POI tap tolerance (dp).
  static const double _poiTolerance = 16;

  /// Snap distance in x direction (concept 8.3: 12 dp).
  static const double _snapDistance = 12;

  /// Nearest POI within [_poiTolerance] (`null` without a hit).
  Poi? _poiAt(Offset position) {
    final view = _controller.currentViewport;
    final pois = ref.read(poiProvider).value;
    if (view == null || pois == null || pois.isEmpty) return null;
    Poi? best;
    var bestDist = _poiTolerance;
    for (final poi in pois) {
      final dist = (view.toScreen(poi.x, poi.y) - position).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = poi;
      }
    }
    return best;
  }

  /// POI to snap to: closer than [_snapDistance] in x direction.
  Poi? _snap(double worldX) {
    // POIs belong to the committed selection: tracing another
    // function does not snap.
    if (_gestures.tracing &&
        _liveName != ref.read(graphSelectionProvider).name) {
      return null;
    }
    final view = _controller.currentViewport;
    final pois = ref.read(poiProvider).value;
    if (view == null || pois == null || pois.isEmpty) return null;
    final px = view.toScreen(worldX, 0).dx;
    Poi? best;
    var bestDist = _snapDistance;
    for (final poi in pois) {
      // Only POIs that are on screen: snapping to an invisible point
      // far above or below would move the trace for no visible reason.
      final y = view.yToPx(poi.y);
      if (!(y >= -8 && y <= view.sizePx.height + 8)) continue;
      final dist = (view.toScreen(poi.x, 0).dx - px).abs();
      if (dist < bestDist) {
        bestDist = dist;
        best = poi;
      }
    }
    return best;
  }

  /// Updates the live trace to [position] (with snapping).
  void _updateTrace(Offset position) {
    final view = _controller.currentViewport;
    if (view == null) return;
    final (worldX, _) = view.toWorld(position);
    if (!worldX.isFinite) return;
    final snapped = _snap(worldX);
    if (snapped != null && snapped != _livePoi) {
      VxHaptics.play(VxHaptic.selection);
    }
    final changed = snapped != _livePoi;
    _livePoi = snapped;
    _liveTraceX.value = snapped?.x ?? worldX;
    _magnifyFocal = position;
    // The magnifier follows the finger on purely vertical drags too (same x).
    if ((changed || _magnify) && mounted) setState(() {});
  }

  /// Commits the live trace to the provider ([GraphGestures] has ended
  /// it).
  void _commitTrace() {
    final name = _liveName;
    final x = _liveTraceX.value;
    final poi = _livePoi;
    _liveName = null;
    _livePoi = null;
    _magnify = false;
    if (name == null || x == null || !x.isFinite) return;
    final selection = ref.read(graphSelectionProvider.notifier);
    if (ref.read(graphSelectionProvider).name == name) {
      selection.setTrace(x, poi: poi, clearPoi: poi == null);
    } else {
      selection.select(name, x, poi: poi);
    }
    if (mounted) setState(() {});
  }

  // ---- Animations ----

  /// Zooms around [focal] with an animation: [divisor] > 1 zooms in,
  /// < 1 zooms out.
  void _animateZoomAt(Offset focal, double divisor, Duration duration) {
    if (_layoutSize.isEmpty) {
      _finishGesture();
      return;
    }
    final from = _controller.viewport.value.clamped();
    final unclamped = zoomViewportAround(
      from,
      _layoutSize,
      focal,
      divisor,
      divisor,
    );
    final to = unclamped.clamped();
    if (to != unclamped) {
      VxHaptics.play(VxHaptic.light);
    }
    if (VxMotion.reducedMotion(context)) {
      _controller.viewport.value = to;
      _finishGesture();
      return;
    }
    _zoomFrom = from;
    _zoomTo = to;
    _zoom.duration = duration;
    _zoom.forward(from: 0);
  }

  /// Animates to [target] (⌂, custom range, rubber-band snap back).
  void _animateTo(GraphViewport target, Duration duration) {
    if (VxMotion.reducedMotion(context)) {
      _controller.viewport.value = target.clamped();
      _finishGesture();
      return;
    }
    _zoomFrom = _controller.viewport.value;
    _zoomTo = target.clamped();
    _zoom.duration = duration;
    _zoom.forward(from: 0);
  }

  void _onZoomTick() {
    final from = _zoomFrom;
    final to = _zoomTo;
    if (from == null || to == null) return;
    final t = VxMotion.move.transform(_zoom.value);
    _controller.viewport.value = GraphViewport(
      centerX: from.centerX + (to.centerX - from.centerX) * t,
      centerY: from.centerY + (to.centerY - from.centerY) * t,
      // Logarithmic scale interpolation (concept 9.9).
      unitsPerPxX: math.exp(
        _logU(from.unitsPerPxX) +
            (_logU(to.unitsPerPxX) - _logU(from.unitsPerPxX)) * t,
      ),
      unitsPerPxY: math.exp(
        _logU(from.unitsPerPxY) +
            (_logU(to.unitsPerPxY) - _logU(from.unitsPerPxY)) * t,
      ),
    );
    if (_zoom.isCompleted) {
      _controller.viewport.value = to;
      _finishGesture();
    }
  }

  static double _logU(double units) => math.log(units.clamp(1e-300, 1e300));

  /// Stamps new POIs with their birth time and starts the appearance
  /// ticker if needed (concept 9.9). With reduced motion POIs appear
  /// fully visible at once.
  void _reconcilePoiBorn(List<Poi> pois) {
    final nowMs = _poiNowMs;
    final reduced = VxMotion.reducedMotion(context);
    final view = _controller.viewport.value;
    final changed = reconcilePoiBorn(
      _poiBorn,
      pois,
      nowMs: reduced ? nowMs - 1000 : nowMs,
      toleranceX: 0.5 * view.unitsPerPxX,
      toleranceY: 0.5 * view.unitsPerPxY,
    );
    if (changed) {
      _poiTick.value = nowMs;
      if (!reduced) _ensurePoiTicker();
    }
  }

  /// Current appearance scales (parallel to [pois]).
  List<double> _poiScales(List<Poi> pois) {
    final nowMs = _poiTick.value;
    return poiAppearScales(
      bornMs: [for (final p in pois) _poiBorn[p] ?? nowMs - 1000],
      nowMs: nowMs,
    );
  }

  void _ensurePoiTicker() {
    if (_poiTicker != null || _poiBorn.isEmpty) return;
    _poiLastElapsed = Duration.zero;
    _poiTicker = createTicker((elapsed) {
      if (!mounted) return;
      _poiNowMs += (elapsed - _poiLastElapsed).inMicroseconds / 1000;
      _poiLastElapsed = elapsed;
      _poiTick.value = _poiNowMs;
      final nowMs = _poiNowMs;
      final n = _poiBorn.length;
      final dur = (200 - (n - 1) * 20).clamp(60.0, 140.0);
      var maxBorn = 0.0;
      for (final b in _poiBorn.values) {
        if (b > maxBorn) maxBorn = b;
      }
      if (nowMs >= maxBorn + (n - 1) * 20 + dur) {
        _poiTicker?.dispose();
        _poiTicker = null;
      }
    });
    _poiTicker!.start();
  }

  void _startFling(Offset velocity) {
    // Reduced motion: no inertia (concept 9.9).
    if (VxMotion.reducedMotion(context)) {
      _finishGesture();
      return;
    }
    _flingTicker?.dispose();
    var vel = velocity;
    var last = Duration.zero;
    var first = true;
    _flingTicker = createTicker((elapsed) {
      if (first) {
        first = false;
        last = elapsed;
        return;
      }
      var dtMs = (elapsed - last).inMicroseconds / 1000;
      last = elapsed;
      if (dtMs <= 0 || dtMs > 50) dtMs = 16;
      vel = vel * math.exp(-0.0015 * dtMs);
      if (vel.distance < 20) {
        _flingTicker?.dispose();
        _flingTicker = null;
        _finishGesture();
        return;
      }
      final v = _controller.viewport.value;
      _controller.viewport.value = v.copyWith(
        centerX: v.centerX - vel.dx * dtMs / 1000 * v.unitsPerPxX,
        centerY: v.centerY + vel.dy * dtMs / 1000 * v.unitsPerPxY,
      );
    });
    _flingTicker!.start();
  }

  void _stopActivities() {
    _flingTicker?.dispose();
    _flingTicker = null;
    if (_zoom.isAnimating) _zoom.stop();
  }

  /// End of gesture: rubber-band snap back or commit.
  void _finishGesture() {
    final v = _controller.viewport.value;
    _gestures.zoomLimitCleared();
    if (v != v.clamped()) {
      _animateTo(v.clamped(), VxMotion.base);
      return;
    }
    // The standard without a stored viewport (launch, ⌂, sheet/span
    // change) stays `null` so it keeps following the sheet.
    final standard =
        ref.read(graphViewportProvider) == null && v == _standard.clamped();
    if (!standard) {
      ref.read(graphViewportProvider.notifier).setViewport(v.clamped());
    }
    _controller.endGesture();
  }

  // ---- Applying a build ----

  /// Takes over what a build computed, once per build and before the
  /// layers paint ([_CanvasFrameSync]): layout, standard viewport, the
  /// viewport of the provider (animated if it differs from the live
  /// one) and the state the controller samples and paints from.
  void _applyFrame(_CanvasFrame frame) {
    _degreesX = frame.degreesX;
    _reconcilePoiBorn(frame.overlayPois);
    final size = frame.size;
    _layoutSize = size;
    _standard = frame.standard;
    if (size != _reportedSize || frame.obscured != _reportedObscured) {
      final obscured = frame.obscured;
      _reportedSize = size;
      _reportedObscured = obscured;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(graphCanvasSizeProvider.notifier).set(size);
          ref.read(graphObscuredBottomProvider.notifier).set(obscured);
        }
      });
    }
    if (!_initialized && !size.isEmpty) {
      // Set first (the listener updates the steps without a fade; it may
      // not fire for an equal value, hence the explicit set), then mark
      // as initialized.
      _controller.viewport.value = (frame.external ?? _standard).clamped();
      final v = _controller.viewport.value;
      _lastStepX = _majorStepX(v.unitsPerPxX);
      _lastStepY = GridMath.majorStep(v.unitsPerPxY);
      _initialized = true;
    }
    _syncFromProvider(frame.external);
    _controller.updateState(
      size: size,
      definitions: frame.definitions,
      functions: frame.functions,
      edit: frame.edit,
      colors: frame.colors,
      selected: frame.selected,
      preview: frame.preview,
    );
  }

  void _syncFromProvider(GraphViewport? external) {
    if (!_initialized || _layoutSize.isEmpty || _gestures.active) return;
    final target = (external ?? _standard).clamped();
    if (target == _controller.viewport.value) return;
    _stopActivities();
    _controller.beginGesture();
    _animateTo(target, VxMotion.emphasized);
  }

  /// The function the canvas treats as selected: the traced one while a
  /// trace runs, otherwise the [selection]. `null` if it is gone, hidden
  /// or does not compile (an outdated selection counts as none).
  String? _validName(
    GraphSelection selection,
    Map<String, FunctionDef> definitions,
    Map<String, CompiledFn> compiled,
  ) {
    final name = _gestures.tracing
        ? (_liveName ?? selection.name)
        : selection.name;
    final def = name == null ? null : definitions[name];
    return def != null && def.visible && compiled.containsKey(name)
        ? name
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final external = ref.watch(graphViewportProvider);
    final span = ref.watch(graphStandardSpanProvider);
    final degreesX = span == autoFitDegreeSpan;
    final functions = ref.watch(graphFunctionsProvider);
    final definitions = ref.watch(workspaceProvider.select((w) => w.functions));
    final edit = ref.watch(graphEditProvider);
    final selection = ref.watch(graphSelectionProvider);
    final pois = ref.watch(poiProvider).value ?? const <Poi>[];
    // Preview curve only in the expanded layout (concept 5.7).
    final preview = useExpandedLayout(context)
        ? ref.watch(graphPreviewProvider)
        : null;
    final colors = VxColors.of(context);
    final showGrid = ref.watch(
      settingsProvider.select((s) => s.graph.showGrid),
    );
    final showLabels = ref.watch(
      settingsProvider.select((s) => s.graph.showLabels),
    );
    final separator = watchDecimalSeparator(ref, context);
    final validName = _validName(selection, definitions, functions.compiled);
    final traceFn = validName == null ? null : functions.compiled[validName];
    final traceColor = validName == null
        ? null
        : colors.functionColor(definitions[validName]!.colorIndex);
    // POIs belong to the committed selection.
    final overlayPois = validName != null && validName == selection.name
        ? pois
        : const <Poi>[];
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final obscured = size.isEmpty
            ? 0.0
            : (widget.obscuredBottomFor?.call(size) ?? 0.0)
                  .clamp(0.0, size.height / 2)
                  .toDouble();
        final liveSignals = Listenable.merge([
          _controller,
          _liveTraceX,
          _poiTick,
        ]);
        // Text summary for screen readers (concept 10.13).
        final summary = graphSummary(AppLocalizations.of(context), [
          for (final def in definitions.values)
            if (def.visible)
              (
                name: def.name,
                pois: def.name == selection.name && validName == selection.name
                    ? pois
                    : const <Poi>[],
              ),
        ], separator: separator);
        return _CanvasFrameSync(
          frame: _CanvasFrame(
            size: size,
            obscured: obscured,
            standard: GraphViewport.standard(
              size.width,
              obscuredBottomPx: obscured,
              xHalfSpan: span,
            ),
            degreesX: degreesX,
            external: external,
            definitions: definitions,
            functions: functions,
            edit: edit,
            colors: colors,
            selected: validName,
            preview: preview,
            overlayPois: overlayPois,
          ),
          onFrame: _applyFrame,
          child: Semantics(
            key: const ValueKey('graphCanvasSemantics'),
            container: true,
            explicitChildNodes: true,
            label: summary,
            child: Stack(
              children: [
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _gestures.pointerDown,
                  onPointerMove: _gestures.pointerMove,
                  onPointerUp: _gestures.pointerUp,
                  onPointerCancel: _gestures.pointerCancel,
                  onPointerSignal: _gestures.pointerSignal,
                  onPointerPanZoomStart: _gestures.panZoomStart,
                  onPointerPanZoomUpdate: _gestures.panZoomUpdate,
                  onPointerPanZoomEnd: _gestures.panZoomEnd,
                  // Each layer in its own RepaintBoundary (concept 10.8).
                  // ClipRect: CustomPaint does not clip by itself; steep curves
                  // would otherwise run over the top bar and status bar.
                  child: ClipRect(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: size,
                        painter: GridPainter(
                          controller: _controller,
                          gridFade: _fade,
                          showGrid: showGrid,
                          showLabels: showLabels,
                          colors: colors,
                          separator: separator,
                          degreesX: degreesX,
                          repaint: Listenable.merge([_controller, _fade]),
                        ),
                        child: RepaintBoundary(
                          child: CustomPaint(
                            size: size,
                            painter: CurvesPainter(
                              controller: _controller,
                              repaint: _controller,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Overlay layer: POIs, trace, guide line (no sampling).
                // `IgnorePointer`: a CustomPaint with a painter would otherwise
                // swallow all taps (hitTestSelf) and the gestures would be dead.
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRect(
                      child: RepaintBoundary(
                        child: ListenableBuilder(
                          listenable: liveSignals,
                          builder: (context, _) => CustomPaint(
                            size: size,
                            painter: OverlayPainter(
                              controller: _controller,
                              traceX: _shownTraceX(),
                              pois: overlayPois,
                              poiScale: _poiScales(overlayPois),
                              traceFn: traceFn,
                              traceColor: traceColor,
                              colors: colors,
                              repaint: liveSignals,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Point card and magnifier (interactive and read-only).
                Positioned.fill(
                  child: ListenableBuilder(
                    listenable: liveSignals,
                    builder: (context, _) =>
                        Stack(children: _overlayWidgets(size)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Trace x as shown: a snapped or tapped POI exactly, a free trace
  /// rounded to a short decimal within its pixel ([traceDisplayX]). The
  /// trace point and the card use the same value, so the pair on the
  /// card is the point that is drawn.
  double? _shownTraceX() {
    final selection = ref.read(graphSelectionProvider);
    final tracing = _gestures.tracing;
    final x = tracing ? _liveTraceX.value : selection.traceX;
    final poi = tracing ? _livePoi : selection.poi;
    final view = _controller.currentViewport;
    if (x == null || poi != null || view == null) return x;
    // An entered position is exact.
    if (!tracing && selection.traceDigits != null) return x;
    return traceDisplayX(x, view.unitsPerPxX);
  }

  /// Point card and magnifier (empty without a valid trace).
  List<Widget> _overlayWidgets(Size size) {
    final selection = ref.read(graphSelectionProvider);
    final view = _controller.currentViewport;
    final tracing = _gestures.tracing;
    final effPoi = tracing ? _livePoi : selection.poi;
    final effX = _shownTraceX();
    final compiled = ref.read(graphFunctionsProvider).compiled;
    final validName = _validName(
      selection,
      ref.read(workspaceProvider).functions,
      compiled,
    );
    final widgets = <Widget>[];
    if (view != null && validName != null && effX != null && effX.isFinite) {
      final fn = compiled[validName]!;
      final y = fn(effX);
      final anchor = y.isFinite
          ? view.toScreen(effX, y)
          : Offset(
              view.toScreen(effX, 0).dx.clamp(0.0, size.width),
              tracing ? _gestures.lastPointer.dy : size.height / 2,
            );
      final l10n = AppLocalizations.of(context);
      final separator = resolveSeparator(
        ref.read(settingsProvider),
        regionLocaleOf(context),
      );
      widgets.add(
        PointCard(
          anchor: anchor,
          canvasSize: size,
          controlsSize: widget.controlsSize,
          avoid: [
            // The other POIs of the selected function that are on screen.
            if (validName == selection.name)
              for (final poi in ref.read(poiProvider).value ?? const <Poi>[])
                if (poi.x != effX)
                  if ((Offset.zero & size).contains(
                    view.toScreen(poi.x, poi.y),
                  ))
                    view.toScreen(poi.x, poi.y),
          ],
          model: pointCardModel(
            title: effPoi != null ? poiTitle(l10n, effPoi) : validName,
            x: effX,
            y: y,
            undefinedText: (x) => l10n.pointCardUndefined(x),
            separator: separator,
            xStep: effPoi == null ? view.unitsPerPxX : null,
            xDigits: tracing || effPoi != null ? null : selection.traceDigits,
            pixelUnitsY: view.unitsPerPxY,
          ),
        ),
      );
    }
    if (_magnify) {
      final colors = VxColors.of(context);
      // max(): on a canvas smaller than the magnifier the upper limit
      // would fall below the lower one (clamp throws).
      final fx = _magnifyFocal.dx.clamp(44.0, math.max(44.0, size.width - 44));
      final fy = (_magnifyFocal.dy - 72).clamp(
        44.0,
        math.max(44.0, size.height - 44),
      );
      widgets.add(
        Positioned(
          left: fx - 44,
          top: fy - 44,
          child: IgnorePointer(
            child: RawMagnifier(
              size: const Size(88, 88),
              magnificationScale: 1.4,
              focalPointOffset: _magnifyFocal - Offset(fx - 44, fy - 44),
              decoration: MagnifierDecoration(
                shape: CircleBorder(side: BorderSide(color: colors.hairline)),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }
}

/// What one build of the canvas computed for its controller: layout,
/// viewports and everything that is sampled and painted.
@immutable
final class _CanvasFrame {
  const _CanvasFrame({
    required this.size,
    required this.obscured,
    required this.standard,
    required this.degreesX,
    required this.external,
    required this.definitions,
    required this.functions,
    required this.edit,
    required this.colors,
    required this.selected,
    required this.preview,
    required this.overlayPois,
  });

  /// Canvas size.
  final Size size;

  /// Height obscured at the bottom (function list sheet in portrait).
  final double obscured;

  /// Standard viewport for [size] and [obscured].
  final GraphViewport standard;

  /// x grid in degrees.
  final bool degreesX;

  /// Viewport of the provider (`null` = standard).
  final GraphViewport? external;

  final Map<String, FunctionDef> definitions;
  final GraphFunctions functions;
  final GraphEditState edit;
  final VxColors colors;

  /// Selected function, if it can be shown.
  final String? selected;

  /// Preview curve of the calculator input (expanded layout).
  final GraphPreview? preview;

  /// POIs of the committed selection.
  final List<Poi> overlayPois;
}

/// Hands every [frame] of the canvas to [onFrame]: once when it enters
/// the tree and once per rebuild, before [child] is built and painted.
///
/// The canvas keeps a controller with sample caches and animations
/// outside the widget tree; this is where a build reaches it. `build`
/// itself only computes the frame.
class _CanvasFrameSync extends StatefulWidget {
  const _CanvasFrameSync({
    required this.frame,
    required this.onFrame,
    required this.child,
  });

  final _CanvasFrame frame;
  final ValueChanged<_CanvasFrame> onFrame;
  final Widget child;

  @override
  State<_CanvasFrameSync> createState() => _CanvasFrameSyncState();
}

class _CanvasFrameSyncState extends State<_CanvasFrameSync> {
  @override
  void initState() {
    super.initState();
    widget.onFrame(widget.frame);
  }

  @override
  void didUpdateWidget(_CanvasFrameSync oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.onFrame(widget.frame);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
