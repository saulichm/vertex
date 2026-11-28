import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';

/// Tells the messages below it what occupies the bottom of the screen,
/// so they float above it instead of covering it (the keypad).
///
/// The design system does not know what that is: whoever does puts
/// this widget above the navigator and answers [obstacleTop] when a
/// message is shown.
final class VxSnackbarInset extends InheritedWidget {
  const VxSnackbarInset({
    super.key,
    required this.obstacleTop,
    required super.child,
  });

  /// Top edge (global y) of what a message must stay clear of at this
  /// moment, `null` if nothing is in the way.
  final double? Function() obstacleTop;

  @override
  bool updateShouldNotify(VxSnackbarInset oldWidget) => false;
}

/// Custom snackbar pill (concept 11.4, no Material look).
///
/// Floats centered above the bottom edge, fades out after [duration].
/// A new message displaces the current one (`hideCurrent` semantics).
///
/// The current message belongs to the overlay it was shown in: once
/// that overlay has left the tree, the message counts as gone. Nothing
/// outlives the widget tree (one test never sees the message of
/// another).
abstract final class VxSnackbar {
  /// Display duration.
  static const Duration duration = Duration(seconds: 4);

  /// Display duration while a screen reader or switch access is on
  /// (`MediaQuery.accessibleNavigation`): finding and activating "Undo"
  /// takes longer there.
  static const Duration accessibleDuration = Duration(seconds: 20);

  static _Shown? _shown;
  static int _sequence = 0;

  /// The current message, if its overlay is still in the tree.
  static _Shown? get _current {
    final shown = _shown;
    if (shown != null && !shown.overlay.mounted) _shown = null;
    return _shown;
  }

  /// `true` while a message is shown.
  @visibleForTesting
  static bool get isShowing => _current != null;

  /// Shows [text] with an optional action ([actionLabel]/[onAction]).
  ///
  /// The pill floats above whatever a [VxSnackbarInset] around
  /// [context] reports at the bottom of the screen (the keypad, so keys
  /// are never covered); otherwise at the bottom edge.
  ///
  /// A message often comes with a change of the page (an entry is
  /// deleted and its page closes). What is in the way then is only
  /// known once that change is laid out, so the position is taken again
  /// after the first frame of the message.
  static void show(
    BuildContext context, {
    required String text,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    hide();
    final id = ++_sequence;
    final overlay = Overlay.of(context);
    // Asked again after [context] may have left the tree: keep the
    // widget, not the context.
    final inset = context.getInheritedWidgetOfExactType<VxSnackbarInset>();
    final height = MediaQuery.sizeOf(context).height;
    double bottom() => _bottomOffset(inset?.obstacleTop(), height);
    final initial = bottom();
    final entry = OverlayEntry(
      builder: (context) => _SnackView(
        id: id,
        bottom: initial,
        settledBottom: bottom,
        text: text,
        actionLabel: actionLabel,
        onAction: () {
          hide();
          onAction?.call();
        },
      ),
    );
    _shown = _Shown(id, entry, overlay);
    overlay.insert(entry);
  }

  /// Bottom offset on a screen of [height]: 16 above an obstacle whose
  /// top edge is [top], otherwise 16 (the view adds the safe area).
  static double _bottomOffset(double? top, double height) {
    if (top == null) return VxTokens.space16;
    return (height - top + VxTokens.space16).clamp(
      VxTokens.space16,
      height - VxTokens.space16,
    );
  }

  /// Hides the current message (no effect without a message).
  static void hide() {
    _current?.entry.remove();
    _shown = null;
  }

  /// Hides [id] if it is still current (auto-dismiss).
  static void _autoHide(int id) {
    if (_current?.id == id) hide();
  }
}

/// A message on screen: its number, its overlay entry and the overlay
/// that holds it.
final class _Shown {
  const _Shown(this.id, this.entry, this.overlay);

  final int id;
  final OverlayEntry entry;
  final OverlayState overlay;
}

/// Displayed message (slide + fade, reduced motion: fade only).
class _SnackView extends StatefulWidget {
  const _SnackView({
    required this.id,
    required this.bottom,
    required this.settledBottom,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final int id;

  /// Bottom offset when the message was shown.
  final double bottom;

  /// Bottom offset for the layout the message appears in.
  final double Function() settledBottom;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_SnackView> createState() => _SnackViewState();
}

class _SnackViewState extends State<_SnackView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: VxMotion.base,
  )..forward();
  Timer? _dismiss;
  late double _bottom = widget.bottom;

  @override
  void initState() {
    super.initState();
    // Still transparent in its first frame: moving it now is not seen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bottom = widget.settledBottom();
      if (bottom != _bottom) setState(() => _bottom = bottom);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Auto-dismiss belongs to the state: dispose cancels it safely.
    // Started once, here instead of initState because of MediaQuery.
    _dismiss ??= Timer(
      MediaQuery.accessibleNavigationOf(context)
          ? VxSnackbar.accessibleDuration
          : VxSnackbar.duration,
      () => VxSnackbar._autoHide(widget.id),
    );
  }

  @override
  void dispose() {
    _dismiss?.cancel();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final reduced = VxMotion.reducedMotion(context);
    final slide = Tween<Offset>(
      begin: reduced ? Offset.zero : const Offset(0, 0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _in, curve: VxMotion.appear));
    return Positioned(
      left: VxTokens.space16,
      right: VxTokens.space16,
      bottom: _bottom,
      child: SafeArea(
        child: SlideTransition(
          position: slide,
          child: FadeTransition(
            opacity: _in,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                // Without an action a tap on the pill hides it (keys never
                // lie underneath, see _bottomOffset). With an action the
                // text does not react: a near miss next to "Undo" must not
                // throw the undo away.
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.actionLabel == null ? VxSnackbar.hide : () {},
                  // Overlay entry without a Scaffold: Material provides the text
                  // style.
                  child: Material(
                    type: MaterialType.transparency,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.commit,
                        borderRadius: BorderRadius.circular(
                          VxTokens.radiusSnackbar,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 16,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Flexible(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  VxTokens.space16,
                                  VxTokens.space12,
                                  widget.actionLabel == null
                                      ? VxTokens.space16
                                      : 0,
                                  VxTokens.space12,
                                ),
                                // Live region: read out when it appears.
                                child: Semantics(
                                  container: true,
                                  liveRegion: true,
                                  child: Text(
                                    widget.text,
                                    style: VxType.body.copyWith(
                                      color: colors.onCommit,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (widget.actionLabel != null)
                              // The whole trailing part of the pill is the
                              // action (at least 44 × 44 dp).
                              Semantics(
                                button: true,
                                child: GestureDetector(
                                  key: const ValueKey('snackbarAction'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: widget.onAction,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                      minHeight: 44,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: VxTokens.space16,
                                      ),
                                      child: Center(
                                        widthFactor: 1,
                                        child: Text(
                                          widget.actionLabel!,
                                          style: VxType.label.copyWith(
                                            color: colors.onCommit,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
