import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Carries the text size of the system past the app-wide limit.
///
/// The app limits the system text size to [VxTokens.maxTextScale]: the
/// keypad, the calculator display and the graph have fixed sizes, and
/// larger text would push the keys out. Pages that only consist of
/// scrollable text wrap themselves in [VxScalableText] and get the
/// system size back, up to [VxTokens.maxPageTextScale].
class VxSystemTextScale extends InheritedWidget {
  /// Publishes [scaler] (the unlimited system value) to [child].
  const VxSystemTextScale({
    super.key,
    required this.scaler,
    required super.child,
  });

  /// Text scaler of the system, before the app-wide limit.
  final TextScaler scaler;

  /// System scaler above [context] (`null` outside the app root).
  static TextScaler? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VxSystemTextScale>()?.scaler;

  @override
  bool updateShouldNotify(VxSystemTextScale oldWidget) =>
      oldWidget.scaler != scaler;
}

/// Lets [child] follow the system text size up to
/// [VxTokens.maxPageTextScale] (scrollable text pages only).
class VxScalableText extends StatelessWidget {
  /// Creates the scope for a text page.
  const VxScalableText({super.key, required this.child});

  /// Page content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final system = VxSystemTextScale.maybeOf(context);
    if (system == null) return child;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: system.clamp(maxScaleFactor: VxTokens.maxPageTextScale),
      ),
      child: child,
    );
  }
}

/// Keeps [child] at the app-wide limit inside a [VxScalableText] page
/// (controls with a fixed height, e.g. the segmented control).
class VxFixedText extends StatelessWidget {
  /// Creates the limit for a fixed-size control.
  const VxFixedText({super.key, required this.child});

  /// Control with fixed dimensions.
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: VxTokens.maxTextScale,
    child: child,
  );
}
