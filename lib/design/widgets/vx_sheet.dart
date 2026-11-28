import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';

/// Custom bottom sheet with detent and spring (concept 11.4).
///
/// Slides in from the bottom (spring), closes via barrier tap, handle
/// drag or [Navigator.pop]. No Material `BottomSheet`.
abstract final class VxSheet {
  /// Shows the sheet with [builder] as content.
  ///
  /// [detent] is the height as a fraction of the screen height (0…1). At
  /// full screen (`1.0`) there is no handle drag (close via button).
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    double detent = 0.9,
    bool dismissible = true,
  }) => showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x8A000000),
    transitionDuration: VxMotion.emphasized,
    pageBuilder: (context, _, _) => _SheetBody(
      detent: detent.clamp(0.0, 1.0),
      dismissible: dismissible,
      child: Builder(builder: builder),
    ),
    transitionBuilder: (context, animation, _, child) {
      // Reduced motion: movement is replaced by a fade (9.9).
      if (VxMotion.reducedMotion(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final slide = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
          .animate(
            CurvedAnimation(
              parent: animation,
              curve: VxMotion.appear,
              reverseCurve: VxMotion.move,
            ),
          );
      return SlideTransition(position: slide, child: child);
    },
  );
}

/// Sheet body with handle and drag to dismiss.
class _SheetBody extends StatefulWidget {
  const _SheetBody({
    required this.detent,
    required this.dismissible,
    required this.child,
  });

  final double detent;
  final bool dismissible;
  final Widget child;

  @override
  State<_SheetBody> createState() => _SheetBodyState();
}

class _SheetBodyState extends State<_SheetBody>
    with SingleTickerProviderStateMixin {
  /// Distance to close by dragging.
  static const double _dismissDistance = 120;

  /// Velocity to close by dragging (dp/s).
  static const double _dismissVelocity = 700;

  late final AnimationController _snap = AnimationController(
    vsync: this,
    duration: VxMotion.base,
  );
  double _drag = 0;
  double _snapFrom = 0;

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final size = MediaQuery.sizeOf(context);
    final height = size.height * widget.detent;
    final draggable = widget.dismissible && widget.detent < 1;
    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedBuilder(
        animation: _snap,
        builder: (context, child) {
          final offset = _drag + _snapFrom * (1 - _snap.value);
          return Transform.translate(offset: Offset(0, offset), child: child);
        },
        // Custom route without a Scaffold: Material provides the text style
        // (otherwise Flutter's error fallback with a yellow underline).
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            height: height,
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.bg,
              borderRadius: widget.detent >= 1
                  ? null
                  : const BorderRadius.vertical(
                      top: Radius.circular(VxTokens.radiusSheet),
                    ),
            ),
            child: SafeArea(
              // Full screen reaches up under the status bar.
              top: widget.detent >= 1,
              child: Column(
                children: [
                  if (draggable)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (details) {
                        setState(() {
                          _drag = (_drag + details.delta.dy).clamp(0.0, height);
                        });
                      },
                      onVerticalDragEnd: (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (_drag > _dismissDistance ||
                            velocity > _dismissVelocity) {
                          Navigator.of(context).pop();
                        } else {
                          _snapFrom = _drag;
                          _drag = 0;
                          _snap.forward(from: 0);
                          setState(() {});
                        }
                      },
                      // Full width: the handle alone is 36 dp wide.
                      child: const SizedBox(
                        width: double.infinity,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: VxTokens.space12,
                          ),
                          child: Center(child: _Grip()),
                        ),
                      ),
                    ),
                  Expanded(child: widget.child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Handle (36 × 5 dp, handle color).
class _Grip extends StatelessWidget {
  const _Grip();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 5,
      decoration: BoxDecoration(
        color: VxColors.of(context).handle,
        borderRadius: BorderRadius.circular(2.5),
      ),
    );
  }
}
