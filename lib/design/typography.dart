import 'package:flutter/material.dart';

/// Typography, see concept 9.3: one family (Inter, bundled).
///
/// Number styles use tabular figures (`tnum`).
abstract final class VxType {
  /// Bundled font family.
  static const String fontFamily = 'Inter';

  static const List<FontFeature> _tnum = [FontFeature.tabularFigures()];

  /// Input row.
  static const TextStyle input = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w400,
    fontFeatures: _tnum,
  );

  /// Live preview.
  static const TextStyle preview = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w400,
    fontFeatures: _tnum,
  );

  /// History expression.
  static const TextStyle historyExpr = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    height: 24 / 17,
    fontWeight: FontWeight.w400,
  );

  /// History result.
  static const TextStyle historyResult = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w400,
    fontFeatures: _tnum,
  );

  /// Current calculation: expression above the confirmed result.
  static const TextStyle currentExpr = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w400,
  );

  /// Current calculation: result on its own line after =.
  static const TextStyle currentResult = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w400,
    fontFeatures: _tnum,
  );

  /// Digit keys.
  static const TextStyle keyDigit = TextStyle(
    fontFamily: fontFamily,
    fontSize: 26,
    fontWeight: FontWeight.w400,
    fontFeatures: _tnum,
  );

  /// Operators (`+ − × ÷ =`).
  static const TextStyle keyOperator = TextStyle(
    fontFamily: fontFamily,
    fontSize: 26,
    fontWeight: FontWeight.w300,
  );

  /// Deck keys.
  static const TextStyle keyFunction = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w500,
  );

  /// Toolbar, `AC`.
  static const TextStyle keyTool = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
  );

  /// Sheet title.
  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    height: 22 / 17,
    fontWeight: FontWeight.w600,
  );

  /// Lists, settings.
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w400,
  );

  /// Tabs, Chips, Labels.
  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    height: 16 / 13,
    fontWeight: FontWeight.w500,
  );

  /// Axis labels, timestamps.
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    fontFeatures: _tnum,
  );
}
