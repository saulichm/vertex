import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';

/// Small anchored popover (concept 11.4).
///
/// Appears above [anchor] (global), below it when space is short.
/// A tap on the barrier closes it without a result.
abstract final class VxPopover {
  /// Shows the popover with [builder] as content.
  ///
  /// [semanticLabel] names the popover for screen readers (a popover
  /// has no visible title).
  static Future<T?> show<T>({
    required BuildContext context,
    required Rect anchor,
    required WidgetBuilder builder,
    double maxWidth = 320,
    String? semanticLabel,
  }) => showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x00000000),
    transitionDuration: VxMotion.fast,
    pageBuilder: (context, _, _) => _PopoverBody(
      anchor: anchor,
      maxWidth: maxWidth,
      // Names the route: announced when the popover opens.
      child: Semantics(
        namesRoute: semanticLabel != null,
        label: semanticLabel,
        explicitChildNodes: true,
        child: Builder(builder: builder),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      // Reduced motion: fade only, no scaling (concept 9.9).
      if (VxMotion.reducedMotion(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final scale = Tween<double>(
        begin: 0.96,
        end: 1,
      ).animate(CurvedAnimation(parent: animation, curve: VxMotion.appear));
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: scale, child: child),
      );
    },
  );
}

/// Positioned popover body.
class _PopoverBody extends StatelessWidget {
  const _PopoverBody({
    required this.anchor,
    required this.maxWidth,
    required this.child,
  });

  final Rect anchor;
  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final size = MediaQuery.sizeOf(context);
    const margin = VxTokens.space16;
    const gap = VxTokens.space8;
    final width = (size.width - 2 * margin).clamp(0.0, maxWidth);
    // Horizontal: centered on the anchor, clamped.
    var left = (anchor.center.dx - width / 2).clamp(
      margin,
      size.width - width - margin,
    );
    if (left.isNaN) left = margin;
    // Vertically, the available space decides (the child measures itself).
    final above = anchor.top - gap;
    final below = size.height - anchor.bottom - gap;
    final top = above >= below;
    // Custom route without a Scaffold: Material provides the text style.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned(
            left: left,
            width: width,
            top: top ? null : anchor.bottom + gap,
            bottom: top ? size.height - anchor.top + gap : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (top ? above : below).clamp(0.0, size.height),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface1,
                  borderRadius: BorderRadius.circular(VxTokens.radiusKey),
                  border: Border.all(color: colors.hairline),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 24,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: SingleChildScrollView(child: child),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
