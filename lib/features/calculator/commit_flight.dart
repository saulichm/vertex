import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../math_render/math_view.dart';
import '../../state/editor_events.dart';
import '../../state/history.dart';

/// Commit flight animation (concept 9.9).
///
/// Non-visual control widget: listens to [lastCommitProvider], shows
/// the committed input in an overlay, interpolates position and size
/// (32 pt → size of the target, `emphasized`) from the input field to
/// the history entry or the current calculation, and consumes the
/// commit afterwards. With reduced motion there is no flight.
final class CommitFlight extends ConsumerStatefulWidget {
  const CommitFlight({super.key, required this.child, required this.inputKey});

  /// Content underneath.
  final Widget child;

  /// Key of the input zone (start of the flight).
  final GlobalKey inputKey;

  @override
  ConsumerState<CommitFlight> createState() => _CommitFlightState();
}

final class _CommitFlightState extends ConsumerState<CommitFlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flight;
  OverlayEntry? _overlay;

  @override
  void initState() {
    super.initState();
    _flight = AnimationController(vsync: this, duration: VxMotion.emphasized)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
  }

  @override
  void dispose() {
    _overlay?.remove();
    _flight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CommitFx?>(lastCommitProvider, (_, next) {
      if (next == null) return;
      if (VxMotion.reducedMotion(context)) {
        ref.read(lastCommitProvider.notifier).clear();
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _start(next));
    });
    return widget.child;
  }

  /// Starts the flight (the entry is built by now).
  void _start(CommitFx fx) {
    if (!mounted) return;
    // The confirmed calculation stays in the same place as the input.
    if (fx.kind == HistoryKind.calculation || fx.kind == HistoryKind.function) {
      _finish();
      return;
    }
    final source = _boxOf(widget.inputKey);
    final target = _boxOfKey(ValueKey('entry:${fx.entryId}'));
    if (source == null || target == null) {
      _finish();
      return;
    }
    _overlay?.remove();
    _overlay = OverlayEntry(
      builder: (context) => AnimatedBuilder(
        animation: _flight,
        builder: (context, _) => _flightWidget(fx, source, target),
      ),
    );
    Overlay.of(context).insert(_overlay!);
    _flight.forward(from: 0);
  }

  /// Overlaid input: position + size interpolated, the end fades out.
  Widget _flightWidget(CommitFx fx, _Box source, _Box target) {
    final t = VxMotion.move.transform(_flight.value);
    final colors = VxColors.of(context);
    final size = 32 + (target.fontSize - 32) * t;
    final dx = source.left + (target.left - source.left) * t;
    final dy = source.top + (target.top - source.top) * t;
    // Last 30 %: crossfade to the finished entry underneath.
    final opacity = _flight.value < 0.7
        ? 1.0
        : 1.0 - (_flight.value - 0.7) / 0.3;
    return Positioned(
      left: dx,
      top: dy,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: MathView(
          row: fx.inputRow,
          fontSize: size,
          textColor: Color.lerp(colors.text1, colors.text2, t),
          secondaryColor: Color.lerp(colors.text1, colors.text2, t),
        ),
      ),
    );
  }

  void _finish() {
    _overlay?.remove();
    _overlay = null;
    if (mounted) ref.read(lastCommitProvider.notifier).clear();
  }

  _Box? _boxOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero);
    return _Box(left: origin.dx, top: origin.dy);
  }

  _Box? _boxOfKey(ValueKey<String> key) {
    // Search through the element tree (the entry has a unique key).
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget.key == key) {
        found = e;
        return;
      }
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    final box = found?.renderObject as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero);
    return _Box(
      left: origin.dx,
      top: origin.dy,
      fontSize: switch (found?.widget) {
        MathView(:final fontSize) => fontSize,
        _ => 17,
      },
    );
  }
}

final class _Box {
  const _Box({required this.left, required this.top, this.fontSize = 32});

  final double left;
  final double top;

  /// Font size of the math view at the target.
  final double fontSize;
}
