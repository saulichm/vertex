/// Central design tokens: spacing, radii, sizes and breakpoints.
///
/// All layout constants from the concept live here (or in
/// `math_render/math_style.dart` for the math layout) and are not
/// hard-coded anywhere else (concept 16.4, rule 4).
abstract final class VxTokens {
  // Grid & spacing (4 dp grid).
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space24 = 24;
  static const double space32 = 32;

  // Page margins.
  static const double marginCompact = 16;
  static const double marginMedium = 24;

  // Top bar & keypad.
  static const double topBarHeight = 52;
  static const double toolbarHeight = 44;
  static const double keyGap = 8;
  static const double keyGapExpanded = 10;

  /// Main field key height u = key width × [keyAspect], clamped to
  /// [keyMinHeight]–[keyMaxHeight] (concept 9.4).
  static const double keyAspect = 0.95;
  static const double keyMinHeight = 52;
  static const double keyMaxHeight = 72;

  /// Main field key height that the display leaves to the keypad on small
  /// phones: the display shrinks for it until, together with the toggle,
  /// it reaches [displayMinHeight]. Matches Apple's minimum tap target.
  static const double keyCompactHeight = 44;

  /// Upper limit for the system text size (concept 9.3). Beyond it, text
  /// pushes the keypad out.
  static const double maxTextScale = 1.3;

  /// Upper limit for pages of scrollable text (settings, library list,
  /// privacy, licenses): they follow the system text size further.
  static const double maxPageTextScale = 2.0;

  /// Deck key height relative to u.
  static const double deckKeyRatio = 0.75;

  /// Deck rows: fixed height, also for two-row pages.
  static const int deckRows = 3;

  /// Display (input zone including history), minimum.
  static const double displayMinHeight = 180;

  /// Fixed space per line for the calculation and the confirmed result.
  static const double displayLineMinHeight = 48;

  /// Result line plus hint line: the same space for the graph preview.
  static const double functionPreviewHeight = displayLineMinHeight + 28;

  /// Display height for the current calculation and input: the keys only
  /// grow as far as they leave this height free (not below
  /// [keyMinHeight]).
  static const double displayPreferredHeight = 240;

  /// Room above the display for calculations higher than their lines
  /// (fractions, also in the numerator and denominator of a fraction):
  /// they grow into it and nothing below them moves. The keypad leaves
  /// it free as long as its keys stay at least [keyMinHeight] high.
  static const double displayHeadroom = 40;

  static const double segmentWidth = 220;
  static const double segmentHeight = 32;

  // Radii.
  static const double radiusKey = 14;
  static const double radiusDeckKey = 10;
  static const double radiusChip = 8;
  static const double radiusSheet = 20;
  static const double radiusSnackbar = 12;

  // Graph.
  static const double curveWidth = 2.5;
  static const double curveWidthSelected = 3.5;
  static const double poiDiameter = 8;
  static const double traceDiameter = 10;

  // Breakpoints (logical width).
  static const double breakpointMedium = 600;
  static const double breakpointExpanded = 840;

  // Adaptive layouts (concept 5.6, 5.7).
  /// Maximum height for the landscape arrangement (phone in landscape).
  static const double landscapeMaxHeight = 600;

  /// Minimum height for the two-column layout. Below it, with system
  /// text at 1.3× and the history open, less than 20 dp remained for the
  /// digit keys (small tablet, foldable).
  static const double expandedMinHeight = 720;

  /// Function list as a sidebar (landscape).
  static const double graphSidebarWidth = 320;

  /// Calculator column in the expanded layout (min/max).
  static const double expandedCalcMin = 420;
  static const double expandedCalcMax = 480;

  /// Preview curve: stroke width + dash pattern 6/4 (concept 9.7).
  static const double previewCurveWidth = 2;
  static const double previewDash = 6;
  static const double previewDashGap = 4;
}
