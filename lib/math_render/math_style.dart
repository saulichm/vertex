import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

/// All layout constants of the math rendering (concept 7.6, 7.2).
///
/// Ratios are given in `em` (multiples of the base size) and are not
/// hard-coded anywhere else (concept 16.4, rule 4). Values marked
/// "agent's choice" are left open by the concept.
abstract final class MathMetrics {
  /// Space on both sides of binary operators (`+ − × ÷`, `≔`).
  static const double opSpacing = 0.22;

  /// Space for implicit multiplication (no symbol).
  static const double implicitGap = 0.06;

  /// Space between a ValueChip and a following digit.
  static const double chipDigitGap = 0.15;

  /// Thickness of fraction bar, vinculum and painted absolute value bars.
  static const double ruleThickness = 0.06;

  /// Overhang of the fraction bar per side.
  static const double fracOverhang = 0.15;

  /// Math axis (fraction bar) above the baseline.
  static const double mathAxis = 0.28;

  /// Clearance between fraction bar and numerator (agent's choice).
  static const double fracNumGap = 0.12;

  /// Clearance between fraction bar and denominator (agent's choice).
  static const double fracDenGap = 0.12;

  /// Scaling of nested fractions (level 1: 100 %).
  static const double fracNestedScale = 0.8;

  /// Space between whole part and fraction of a mixed fraction.
  static const double mixedFractionGap = 0.18;

  /// Minimum scaling of fractions (relative to the root em).
  static const double fracMinScale = 0.6;

  /// Scaling of exponents.
  static const double supScale = 0.7;

  /// Raise of the exponent baseline above the base baseline.
  static const double supRaise = 0.45;

  /// Minimum scaling of exponents (relative to the root em).
  static const double supMinScale = 0.55;

  /// Scaling of the root index.
  static const double rootIndexScale = 0.55;

  /// Overhang of the vinculum to the right of the radicand (agent's choice).
  static const double rootOverhang = 0.05;

  /// Clearance between vinculum and radicand (agent's choice).
  static const double rootGap = 0.06;

  /// Width of the root hook (agent's choice).
  static const double rootHookWidth = 0.35;

  /// Parentheses/bars are font glyphs while the content is at most this
  /// much (in em) taller than a line of text (concept 7.6: "≤ 1.2 em",
  /// i.e. one line; rounding of the measured line height needs slack).
  static const double glyphParenTolerance = 0.02;

  /// Clearance above/below the content of painted parentheses (agent's choice).
  static const double parenClearance = 0.1;

  /// Stroke width of painted parentheses (agent's choice, matching Inter).
  static const double parenThickness = 0.08;

  /// Scaling of function names.
  static const double funcNameScale = 0.95;

  /// Opacity of function names (secondary color × 90 %).
  static const double funcNameOpacity = 0.9;

  /// Space after the comma between function arguments (agent's choice).
  static const double funcArgGap = 0.2;

  /// Scaling of the `log` base (agent's choice).
  static const double logBaseScale = 0.7;

  /// Drop of the `log` base below the baseline (agent's choice).
  static const double logBaseDrop = 0.25;

  /// Gap between `:` and `=` in the composed `≔` (agent's choice).
  ///
  /// Inter does not contain U+2254, so `≔` is built from two glyphs.
  static const double assignGap = -0.02;

  /// Corner radius of the ValueChip capsule.
  static const double chipRadius = 0.25;

  /// Inner padding of the ValueChip capsule (all around).
  static const double chipPadding = 0.15;

  /// Scaling of the ValueChip content.
  static const double chipScale = 0.9;

  /// Width of empty slots (placeholders).
  static const double placeholderWidth = 0.55;

  /// Height of empty slots (placeholders).
  static const double placeholderHeight = 0.75;

  /// Border width of the placeholder in dp (not em).
  static const double placeholderBorder = 1;

  /// Dash of the dashed placeholder border in dp.
  static const double placeholderDash = 3;

  /// Gap of the dashed placeholder border in dp.
  static const double placeholderDashGap = 2;

  /// Corner radius of the placeholder in dp (agent's choice).
  static const double placeholderRadius = 3;

  /// Fill opacity of a marked structure (concept 7.5: signal × 16 %).
  static const double markOpacity = 0.16;

  /// Overhang of the mark fill around the structure in dp.
  static const double markInflate = 2;

  /// Width of the caret in dp (agent's choice, iOS convention).
  static const double caretWidth = 2;
}

/// Style of the math rendering: base size, colors, number format.
///
/// The layout computes the scaling of individual slots (exponents,
/// fractions, …) from [MathMetrics]; [em] is the root size. The number
/// format ([numberFormat]) only concerns chip contents: everything else
/// in a row is typed character by character.
@immutable
final class MathStyle {
  const MathStyle({
    required this.em,
    required this.text,
    required this.secondary,
    required this.tertiary,
    required this.signal,
    required this.chipBackground,
    this.decimalSeparator = ',',
    this.preferFractions = false,
    this.formatMode = NumberFormatMode.auto,
    this.formatDigits = 6,
    this.digitGrouping = true,
  }) : assert(em > 0),
       assert(decimalSeparator == ',' || decimalSeparator == '.');

  /// Base size in dp (font size at scale 1).
  final double em;

  /// Primary text (operands, operators, rules).
  final Color text;

  /// Secondary color (parentheses, absolute values, base of function names).
  final Color secondary;

  /// Tertiary color (placeholders, ghost parentheses).
  final Color tertiary;

  /// Signal color (frame of the active slot).
  final Color signal;

  /// Background of the ValueChip capsule.
  final Color chipBackground;

  /// Decimal separator in chip contents (resolved from the locale).
  final String decimalSeparator;

  /// Prefer fractions in chip contents (auto mode).
  final bool preferFractions;

  /// Format mode of chip contents.
  final NumberFormatMode formatMode;

  /// Digits of chip contents (Fix: decimal places; Sci/Eng: significant
  /// digits).
  final int formatDigits;

  /// Group the integer digits of chip contents in threes.
  final bool digitGrouping;

  /// Format of chip contents: the one results are shown in, always
  /// decimal (concept 10.5).
  FormatSettings get numberFormat => FormatSettings(
    mode: formatMode,
    digits: formatDigits,
    separator: decimalSeparator,
    grouping: digitGrouping,
    preferFractions: preferFractions,
  );

  /// Color of function names (secondary color × 90 %).
  Color get functionName =>
      secondary.withValues(alpha: MathMetrics.funcNameOpacity);

  @override
  bool operator ==(Object other) =>
      other is MathStyle &&
      other.em == em &&
      other.text == text &&
      other.secondary == secondary &&
      other.tertiary == tertiary &&
      other.signal == signal &&
      other.chipBackground == chipBackground &&
      other.decimalSeparator == decimalSeparator &&
      other.preferFractions == preferFractions &&
      other.formatMode == formatMode &&
      other.formatDigits == formatDigits &&
      other.digitGrouping == digitGrouping;

  @override
  int get hashCode => Object.hash(
    em,
    text,
    secondary,
    tertiary,
    signal,
    chipBackground,
    decimalSeparator,
    preferFractions,
    formatMode,
    formatDigits,
    digitGrouping,
  );
}
