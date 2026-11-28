import 'package:flutter/material.dart';

import 'colors.dart';
import 'typography.dart';

/// ThemeData foundation: `MaterialApp` with a neutralized Material look.
///
/// All visible components come from `design/widgets`; ripple is disabled
/// globally (concept 16.3).
ThemeData buildVxTheme(Brightness brightness) {
  final colors = brightness == Brightness.dark ? VxColors.dark : VxColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.signal,
    onPrimary: colors.bg,
    secondary: colors.text2,
    onSecondary: colors.bg,
    error: colors.error,
    onError: colors.bg,
    surface: colors.surface1,
    onSurface: colors.text1,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    fontFamily: VxType.fontFamily,
    textTheme: TextTheme(
      displayLarge: VxType.input.copyWith(color: colors.text1),
      titleLarge: VxType.title.copyWith(color: colors.text1),
      bodyLarge: VxType.body.copyWith(color: colors.text1),
      bodyMedium: VxType.body.copyWith(color: colors.text1),
      labelLarge: VxType.label.copyWith(color: colors.text1),
      bodySmall: VxType.caption.copyWith(color: colors.text2),
    ),
    iconTheme: IconThemeData(color: colors.text1, size: 20),
    dividerColor: colors.hairline,
  );
}
