import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';

/// Custom confirmation dialog (concept 11.4, no Material look).
///
/// Used for "Reset all data" (concept 5.5) and for discarding unsaved
/// changes of a definition.
abstract final class VxDialog {
  /// Asks [title]/[message]; result `true` = confirmed.
  static Future<bool> confirm({
    required BuildContext context,
    required String title,
    required String message,
    required String cancelLabel,
    required String confirmLabel,
    bool destructive = false,
  }) async =>
      await showGeneralDialog<bool>(
        context: context,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(context)
            .modalBarrierDismissLabel,
        barrierColor: const Color(0x8A000000),
        transitionDuration: VxMotion.fast,
        pageBuilder: (context, _, _) => _DialogBody(
          title: title,
          message: message,
          cancelLabel: cancelLabel,
          confirmLabel: confirmLabel,
          destructive: destructive,
        ),
        transitionBuilder: (context, animation, _, child) {
          // Reduced motion: fade only, no scaling (9.9).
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
      ) ??
      false;
}

/// Centered dialog card (max. 320 dp).
class _DialogBody extends StatelessWidget {
  const _DialogBody({
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.destructive,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    // Custom route without a Scaffold: Material provides the text style.
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Container(
              margin: const EdgeInsets.all(VxTokens.space24),
              padding: const EdgeInsets.all(VxTokens.space24),
              decoration: BoxDecoration(
                color: colors.surface1,
                borderRadius: BorderRadius.circular(VxTokens.radiusKey),
              ),
              // Scrolls if the height is too small (phone in landscape
              // with large text).
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Names the route: screen readers announce the title
                    // when the dialog opens.
                    Semantics(
                      namesRoute: true,
                      header: true,
                      child: Text(
                        title,
                        style: VxType.title.copyWith(color: colors.text1),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: VxTokens.space8),
                    Text(
                      message,
                      style: VxType.body.copyWith(color: colors.text2),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: VxTokens.space24),
                    Row(
                      children: [
                        Expanded(
                          child: _Button(
                            label: cancelLabel,
                            primary: false,
                            onTap: () => Navigator.of(context).pop(false),
                          ),
                        ),
                        const SizedBox(width: VxTokens.space12),
                        Expanded(
                          child: _Button(
                            label: confirmLabel,
                            primary: true,
                            destructive: destructive,
                            onTap: () => Navigator.of(context).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dialog button (primary inverted, destructive in the error color).
class _Button extends StatelessWidget {
  const _Button({
    required this.label,
    required this.primary,
    required this.onTap,
    this.destructive = false,
  });

  final String label;
  final bool primary;
  final bool destructive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final bg = !primary
        ? colors.surface2
        : destructive
        ? colors.error
        : colors.commit;
    final fg = !primary ? colors.text1 : colors.onCommit;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: VxTokens.space12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(VxTokens.radiusChip),
          ),
          child: Text(
            label,
            style: VxType.label.copyWith(color: fg),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
