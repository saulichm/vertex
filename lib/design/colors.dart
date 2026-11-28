import 'package:flutter/material.dart';

/// Color tokens, see concept 9.2.
///
/// The UI is neutral; color is only used for functions (palette index),
/// focus/cursor (signal color) and errors.
@immutable
final class VxColors {
  const VxColors._({
    required this.brightness,
    required this.bg,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.keyDigit,
    required this.keyOp,
    required this.keyPressed,
    required this.deckKey,
    required this.hairline,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.keyPlaceholder,
    required this.keyShift,
    required this.handle,
    required this.signal,
    required this.commit,
    required this.onCommit,
    required this.error,
    required this.gridMajor,
    required this.gridMinor,
    required this.functionPalette,
  });

  /// Brightness of the matching theme.
  final Brightness brightness;

  /// App and graph background.
  final Color bg;

  /// Digit keys, sheets.
  final Color surface1;

  /// Operator/template keys, chips.
  final Color surface2;

  /// Pressed state, popover.
  final Color surface3;

  /// Digit key surface.
  final Color keyDigit;

  /// Operator/template key surface (clearly distinct from [keyDigit]).
  final Color keyOp;

  /// Pressed state of all keys (except commit).
  final Color keyPressed;

  /// Deck function keys: a quiet tone between `bg` and [keyOp], so the
  /// tap area is visible without competing with the digits
  /// ([keyDigit]).
  final Color deckKey;

  /// Dividers.
  final Color hairline;

  /// Primary text, results.
  final Color text1;

  /// Expressions in the history, preview.
  final Color text2;

  /// Placeholders, ghost parentheses, hints (non-essential).
  final Color text3;

  /// Outline of empty slots (`□`) in key labels: ≥ 3:1 on all key
  /// surfaces (graphical object, WCAG 1.4.11).
  final Color keyPlaceholder;

  /// Second-function labels (SHIFT, concept 6.3): warm gold like the
  /// print above the keys of a school calculator; ≥ 4.5:1 on the deck
  /// surface and ≥ 3:1 on pressed keys.
  final Color keyShift;

  /// Drag handles (sheet grip, keypad grip): ≥ 3:1 on `bg` and
  /// [surface1] (graphical object, WCAG 1.4.11).
  final Color handle;

  /// Cursor, active slot, focus, selection.
  final Color signal;

  /// `=` key surface (inverted, not colored).
  final Color commit;

  /// `=` glyph.
  final Color onCommit;

  /// Error messages.
  final Color error;

  /// Major grid.
  final Color gridMajor;

  /// Minor grid.
  final Color gridMinor;

  /// Function palette in the order colors are assigned (concept 9.2).
  final List<Color> functionPalette;

  /// Function color for a palette index (cyclic).
  Color functionColor(int paletteIndex) =>
      functionPalette[paletteIndex % functionPalette.length];

  /// Colors of the active theme.
  static VxColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// Dark theme (hero theme).
  static const VxColors dark = VxColors._(
    brightness: Brightness.dark,
    bg: Color(0xFF0E0F11),
    surface1: Color(0xFF191B1F),
    surface2: Color(0xFF22252A),
    surface3: Color(0xFF2D3137),
    // Digits and operators separated more clearly: previously
    // (surface1/surface2) 1.12:1, now 1.29:1 as in the light theme.
    keyDigit: Color(0xFF1C1E23),
    keyOp: Color(0xFF2E3238),
    keyPressed: Color(0xFF3A3F46),
    deckKey: Color(0xFF17191C),
    hairline: Color(0xFF2A2D33),
    text1: Color(0xFFF1F2F4),
    text2: Color(0xFF9AA0A9),
    text3: Color(0xFF5D636C),
    keyPlaceholder: Color(0xFF848A94),
    keyShift: Color(0xFFD9A93E),
    handle: Color(0xFF6C727B),
    signal: Color(0xFF8B9BFF),
    commit: Color(0xFFF1F2F4),
    onCommit: Color(0xFF0E0F11),
    error: Color(0xFFFF6B6B),
    gridMajor: Color(0xFF23262B),
    gridMinor: Color(0xFF17191C),
    functionPalette: [
      Color(0xFFFF7A5C), // coral
      Color(0xFF4FB0FF), // sky
      Color(0xFF45D6A0), // mint
      Color(0xFFFFC24D), // amber
      Color(0xFFD08CFF), // orchid
      Color(0xFFFF7FBF), // rose
      Color(0xFF9BE15D), // lime
      Color(0xFF43E0D8), // cyan
      Color(0xFF6E8FFF), // indigo
      Color(0xFFE05CE0), // magenta
    ],
  );

  /// Light theme.
  static const VxColors light = VxColors._(
    brightness: Brightness.light,
    bg: Color(0xFFF5F5F3),
    surface1: Color(0xFFFFFFFF),
    surface2: Color(0xFFEAEAE7),
    surface3: Color(0xFFDCDCD8),
    // Operators slightly darker than surface2 so the deck fits in
    // between (digit/operator 1.29:1).
    keyDigit: Color(0xFFFFFFFF),
    keyOp: Color(0xFFE3E3DF),
    keyPressed: Color(0xFFD6D6D1),
    deckKey: Color(0xFFEDEDEA),
    hairline: Color(0xFFDEDED9),
    text1: Color(0xFF111214),
    text2: Color(0xFF5C6069),
    text3: Color(0xFFA3A7AE),
    keyPlaceholder: Color(0xFF777C84),
    keyShift: Color(0xFF8A5A00),
    handle: Color(0xFF80858D),
    signal: Color(0xFF3D4FE0),
    commit: Color(0xFF111214),
    onCommit: Color(0xFFF5F5F3),
    // Contrast on bg: 4.7 (minimum 4.5, concept 10.13).
    error: Color(0xFFCE3030),
    gridMajor: Color(0xFFE2E2DE),
    gridMinor: Color(0xFFEDEDEA),
    functionPalette: [
      Color(0xFFD9472B), // coral
      Color(0xFF1F74D6), // sky
      Color(0xFF0E9466), // mint
      Color(0xFFB57A00), // amber
      Color(0xFF9145D6), // orchid
      Color(0xFFC93A86), // rose
      Color(0xFF5C8A1F), // lime
      Color(0xFF0E9E96), // cyan
      Color(0xFF3D5BD6), // indigo
      Color(0xFFA83AA8), // magenta
    ],
  );
}
