import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/haptics.dart';
import '../design/motion.dart';
import '../l10n/src/app_localizations.dart';
import '../math_render/layout.dart';
import '../math_render/math_style.dart';
import '../math_render/math_view.dart';
import '../state/editor_events.dart';
import '../state/editor_notifier.dart';
import '../state/key_action.dart';

/// Interactive calculator input row (concept 7.4).
///
/// A tap sets the cursor (hit test), dragging horizontally moves it
/// step by step (14 dp, magnifier, haptics), the caret blinks after
/// 500 ms of inactivity (period 1 s) and follows scrolling. On
/// [commitShakeProvider] the row shakes (concept 9.9).
final class MathEditorView extends ConsumerStatefulWidget {
  const MathEditorView({
    super.key,
    this.fontSize = 32,
    this.onTap,
    this.editorProvider,
    this.rightAligned = false,
    this.shrinkToFit = true,
  });

  /// Base size of the row.
  final double fontSize;

  /// Alignment within the visible input row.
  final bool rightAligned;

  /// An editor outside the calculator display may shrink when space is short.
  final bool shrinkToFit;

  /// Tap on the row (e.g. expand the keypad).
  final VoidCallback? onTap;

  /// Bound editor (`null` = calculator, the detail uses the detail editor).
  final NotifierProvider<EditorNotifier, EditorState>? editorProvider;

  /// Cursor step width while dragging (concept 7.4).
  static const double dragStep = 14;

  /// Blink grace period after input (concept 7.4).
  static const Duration blinkGrace = Duration(milliseconds: 500);

  /// Blink period (concept 7.4).
  static const Duration blinkPeriod = Duration(seconds: 1);

  /// Shake: duration (concept 9.9).
  static const Duration shakeDuration = Duration(milliseconds: 260);

  /// Shake: amplitude (concept 9.9).
  static const double shakeAmplitude = 6;

  @override
  ConsumerState<MathEditorView> createState() => _MathEditorViewState();
}

final class _MathEditorViewState extends ConsumerState<MathEditorView>
    with TickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _mathKey = GlobalKey();
  final TextMeasureCache _measureCache = TextMeasureCache();
  late final AnimationController _shake;
  Timer? _blinkTimer;

  /// Caret visibility (blinking only rebuilds the [MathView], not the
  /// whole editor).
  final ValueNotifier<bool> _caretVisible = ValueNotifier(true);

  bool _dragging = false;
  double _dragRest = 0;

  /// Insert animation (concept 9.9): fresh slot and scale 0.8 → 1.
  int _seenPulse = 0;

  /// A notifier, like the caret: the animation only repaints the
  /// [MathView] instead of rebuilding the editor on every frame.
  final ValueNotifier<_Fresh> _fresh = ValueNotifier(_Fresh.none);
  Ticker? _freshTicker;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: MathEditorView.shakeDuration,
    );
    _armBlink();
    // A view that mounts with content (recalled calculation, definition
    // editor) starts scrolled to the caret, not to the start of the row.
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealCaret());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _shake.dispose();
    _blinkTimer?.cancel();
    _caretVisible.dispose();
    _freshTicker?.dispose();
    _fresh.dispose();
    _measureCache.dispose();
    super.dispose();
  }

  MathRenderObject? get _render =>
      _mathKey.currentContext?.findRenderObject() as MathRenderObject?;

  /// Bound editor (calculator by default).
  NotifierProvider<EditorNotifier, EditorState> get _boundProvider =>
      widget.editorProvider ?? calculatorEditorProvider;

  @override
  Widget build(BuildContext context) {
    final provider = widget.editorProvider ?? calculatorEditorProvider;
    final state = ref.watch(provider);
    ref.listen<EditorState>(provider, (previous, next) {
      if (previous != next) {
        _onEditorChanged();
        WidgetsBinding.instance.addPostFrameCallback((_) => _revealCaret());
        // Structure insertion → animate the new placeholder; any other
        // change ends the animation (no setState: the rebuild caused by
        // the provider change picks up the fields).
        final pulse = ref.read(provider.notifier).insertPulse;
        if (pulse != _seenPulse) {
          _seenPulse = pulse;
          _startFreshSlot(next);
        } else if (_fresh.value.slot != null) {
          _clearFreshSlot();
        }
      }
    });
    ref.listen<int>(commitShakeProvider, (previous, next) {
      if (next != previous && !MediaQuery.disableAnimationsOf(context)) {
        _shake.forward(from: 0);
      }
    });
    // Spoken text for screen readers (concept 10.13, read-only: not a
    // text field, so no system keyboard pops up).
    final l10n = AppLocalizations.of(context);
    final speech = state.root.isEmpty
        ? l10n.speechEmptyInput
        : toSpeech(state.root);
    void act(KeyAction action) =>
        ref.read(provider.notifier).handleAction(action);
    return Semantics(
      container: true,
      readOnly: true,
      label: speech,
      // The caret can be moved without the keypad (screen reader menu).
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.speechLeft): () =>
            act(const MoveLeftAction()),
        CustomSemanticsAction(label: l10n.speechRight): () =>
            act(const MoveRightAction()),
      },
      child: AnimatedBuilder(
        animation: _shake,
        builder: (context, child) =>
            Transform.translate(offset: Offset(_shakeOffset, 0), child: child),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final em = _fitEm(state.root, maxWidth);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // The caret straddles the row edge by half its width: the
                // clip leaves that much room so it is never cut in half.
                ClipRect(
                  clipper: const _CaretRoomClipper(),
                  child: SingleChildScrollView(
                    clipBehavior: Clip.none,
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: maxWidth.isFinite ? maxWidth : 0,
                      ),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (details) {
                          _placeCursor(
                            _render?.globalToLocal(details.globalPosition) ??
                                details.localPosition,
                          );
                          widget.onTap?.call();
                        },
                        onHorizontalDragStart: (_) => _beginDrag(),
                        onHorizontalDragUpdate: (details) =>
                            _dragBy(details.delta.dx),
                        onHorizontalDragEnd: (_) => _endDrag(),
                        onHorizontalDragCancel: _endDrag,
                        child: Align(
                          alignment: widget.rightAligned
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          widthFactor: 1,
                          child: ListenableBuilder(
                            listenable: Listenable.merge([
                              _caretVisible,
                              _fresh,
                            ]),
                            builder: (context, _) => MathView(
                              key: _mathKey,
                              row: state.root,
                              fontSize: em,
                              cursor: state.cursor,
                              showCaret: _caretVisible.value,
                              activeSlot: state.cursor.row,
                              freshSlot: _fresh.value.slot,
                              freshScale: _fresh.value.scale,
                              markedStructure: state.markedStructure,
                              semantics: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_dragging)
                  _caretMagnifier(state, em) ?? const SizedBox.shrink(),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Font size: shrinks step by step down to ~22 pt, then scrolling.
  ///
  /// Factors [1, 0.875, 0.75, 0.6875] (at 32 pt: 32, 28, 24, 22).
  double _fitEm(MathRow row, double maxWidth) {
    if (!widget.shrinkToFit || !maxWidth.isFinite) return widget.fontSize;
    for (final factor in [1.0, 0.875, 0.75, 0.6875]) {
      final em = widget.fontSize * factor;
      final w = layout(
        row,
        mathStyleOf(context, fontSize: em),
        cache: _measureCache,
      ).box.width;
      if (w <= maxWidth) return em;
    }
    return widget.fontSize * 0.6875;
  }

  /// Shake offset: ±6 dp, 3 cycles, damped (concept 9.9).
  double get _shakeOffset {
    if (!_shake.isAnimating && _shake.value == 0) return 0;
    final t = _shake.value;
    return MathEditorView.shakeAmplitude *
        math.sin(3 * 2 * math.pi * t) *
        (1 - t);
  }

  void _onEditorChanged() {
    _caretVisible.value = true;
    _armBlink();
  }

  /// Starts the insert animation for the slot at the cursor (concept 9.9:
  /// the placeholder scales 0.8 → 1 over `fast`). Only for empty slots;
  /// skipped with reduced motion.
  void _startFreshSlot(EditorState next) {
    _freshTicker?.dispose();
    _freshTicker = null;
    final slot = next.cursor.row;
    final row = EditorOps.rowAt(next.root, slot);
    if (row == null ||
        row.nodes.isNotEmpty ||
        VxMotion.reducedMotion(context)) {
      _fresh.value = _Fresh.none;
      return;
    }
    _fresh.value = _Fresh(slot, 0.8);
    final totalUs = VxMotion.fast.inMicroseconds;
    _freshTicker = createTicker((elapsed) {
      if (!mounted) return;
      final t = (elapsed.inMicroseconds / totalUs).clamp(0.0, 1.0);
      final done = t >= 1;
      _fresh.value = done
          ? _Fresh.none
          : _Fresh(slot, 0.8 + 0.2 * VxMotion.appear.transform(t));
      if (done) {
        _freshTicker?.dispose();
        _freshTicker = null;
      }
    });
    _freshTicker!.start();
  }

  void _clearFreshSlot() {
    _freshTicker?.dispose();
    _freshTicker = null;
    _fresh.value = _Fresh.none;
  }

  /// Restarts the blink grace period (concept 7.4).
  ///
  /// After the grace period the caret turns invisible immediately and
  /// then keeps blinking at half the period (full period 1 s).
  void _armBlink() {
    _blinkTimer?.cancel();
    _blinkTimer = Timer(MathEditorView.blinkGrace, () {
      if (!mounted) return;
      _caretVisible.value = false;
      _blinkTimer = Timer.periodic(MathEditorView.blinkPeriod ~/ 2, (_) {
        if (!mounted) return;
        _caretVisible.value = !_caretVisible.value;
      });
    });
  }

  /// Scrolls the caret into the visible area.
  ///
  /// The target is clamped to the scroll range: an unclamped jump past
  /// the end made the row spring back on every key.
  void _revealCaret() {
    if (!mounted || !_scroll.hasClients) return;
    final render = _render;
    final layout = render?.currentLayout;
    if (render == null || layout == null) return;
    final cursor = ref.read(_boundProvider).cursor;
    final caret = tryCaretRect(layout, cursor);
    if (caret == null) return;
    final position = _scroll.position;
    final viewport = position.context.storageContext.findRenderObject();
    // Caret in scroll content coordinates (the row may be padded/aligned).
    final offset = position.pixels;
    final origin =
        render.localToGlobal(Offset.zero, ancestor: viewport).dx + offset;
    const margin = 8.0;
    final left = origin + caret.left;
    final right = origin + caret.right;
    final extent = position.viewportDimension;
    double clamp(double target) => target
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (left - margin < offset) {
      _scroll.jumpTo(clamp(left - margin));
    } else if (right + margin > offset + extent) {
      _scroll.jumpTo(clamp(right + margin - extent));
    }
  }

  void _placeCursor(Offset localPosition) {
    final layout = _render?.currentLayout;
    if (layout == null) return;
    final cursor = hitTest(layout, localPosition);
    ref.read(_boundProvider.notifier).handleAction(SetCursorAction(cursor));
  }

  void _beginDrag() {
    setState(() {
      _dragging = true;
      _dragRest = 0;
    });
    _caretVisible.value = true;
    _armBlink();
  }

  /// Drags the cursor step by step (14 dp); one "selection" haptic per
  /// step that actually moves the caret, none at the ends of the row.
  void _dragBy(double dx) {
    _dragRest += dx;
    final notifier = ref.read(_boundProvider.notifier);
    while (_dragRest >= MathEditorView.dragStep) {
      _dragRest -= MathEditorView.dragStep;
      if (notifier.dragCursor(right: true)) {
        VxHaptics.play(VxHaptic.selection);
      }
    }
    while (_dragRest <= -MathEditorView.dragStep) {
      _dragRest += MathEditorView.dragStep;
      if (notifier.dragCursor(right: false)) {
        VxHaptics.play(VxHaptic.selection);
      }
    }
  }

  void _endDrag() {
    if (_dragging) setState(() => _dragging = false);
  }

  /// Magnifier above the caret while dragging (concept 7.4).
  Widget? _caretMagnifier(EditorState state, double em) {
    final render = _render;
    final layout = render?.currentLayout;
    if (render == null || layout == null || !_scroll.hasClients) return null;
    // The layout is one frame behind while a key is typed during a drag:
    // skip the magnifier for that frame instead of throwing.
    final caret = tryCaretRect(layout, state.cursor);
    if (caret == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _dragging) setState(() {});
      });
      return null;
    }
    final caretCenter = Offset(caret.center.dx, caret.center.dy);
    // Caret position relative to the stack (subtract scrolling).
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final caretGlobal = render.localToGlobal(caretCenter);
    final caretLocal = box.globalToLocal(caretGlobal);
    return Positioned(
      left: caretLocal.dx - CursorMagnifier.width / 2,
      top: caretLocal.dy - 8 - CursorMagnifier.height,
      child: CursorMagnifier(
        row: state.root,
        cursor: state.cursor,
        caretCenter: caretCenter,
        fontSize: em,
      ),
    );
  }
}

/// Insert animation state: the fresh slot and its scale (0.8 → 1).
@immutable
final class _Fresh {
  const _Fresh(this.slot, this.scale);

  static const _Fresh none = _Fresh(null, 1);

  final EditorPath? slot;
  final double scale;

  @override
  bool operator ==(Object other) =>
      other is _Fresh && other.slot == slot && other.scale == scale;

  @override
  int get hashCode => Object.hash(slot, scale);
}

/// Clips to the bounds widened by half a caret on both sides.
final class _CaretRoomClipper extends CustomClipper<Rect> {
  const _CaretRoomClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -MathMetrics.caretWidth / 2,
    0,
    size.width + MathMetrics.caretWidth / 2,
    size.height,
  );

  @override
  bool shouldReclip(_CaretRoomClipper oldClipper) => false;
}

/// Magnifier above the cursor while dragging: 1.4× view (concept 7.4).
///
/// A custom zoom view (no platform magnifier): the content is scaled
/// around [caretCenter] and shifted so that the caret lies in the
/// middle of the magnifier.
final class CursorMagnifier extends StatelessWidget {
  const CursorMagnifier({
    super.key,
    required this.row,
    required this.cursor,
    required this.caretCenter,
    required this.fontSize,
  });

  /// Magnification (concept 7.4).
  static const double scale = 1.4;

  /// Magnifier size.
  static const double width = 140;
  static const double height = 64;

  /// Input row.
  final MathRow row;

  /// Cursor (the caret is visible).
  final Cursor cursor;

  /// Caret center in content coordinates (center of the zoom).
  final Offset caretCenter;

  /// Base size of the row.
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    const center = Offset(
      CursorMagnifier.width / 2,
      CursorMagnifier.height / 2,
    );
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: CursorMagnifier.width,
        height: CursorMagnifier.height,
        child: Transform.translate(
          offset: center - caretCenter,
          child: Transform.scale(
            scale: CursorMagnifier.scale,
            origin: caretCenter,
            child: MathView(
              row: row,
              fontSize: fontSize,
              cursor: cursor,
              showCaret: true,
              semantics: false,
            ),
          ),
        ),
      ),
    );
  }
}
