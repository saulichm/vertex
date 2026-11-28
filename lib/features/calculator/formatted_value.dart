import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/typography.dart';
import '../../math_render/math_view.dart';

/// Formatted number as a widget (concept 7.6).
///
/// Fractions as a 2D fraction, powers of ten as `×10ⁿ` with a real
/// exponent, everything else as text (tabular). An `E` never appears in
/// the UI.
final class FormattedValueView extends StatelessWidget {
  const FormattedValueView({
    super.key,
    required this.formatted,
    required this.fontSize,
    this.color,
    this.separator = ',',
    this.grouping = true,
  });

  /// Formatted number.
  final FormattedNumber formatted;

  /// Font size.
  final double fontSize;

  /// Text color (default: primary text).
  final Color? color;

  /// Decimal separator.
  final String separator;

  /// Thousands grouping (text representation only).
  final bool grouping;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final fg = color ?? colors.text1;
    final equality = formatted.isExact ? '= ' : '≈ ';
    final row = _mathRow();
    if (row == null) {
      return Text(
        formatted.toDisplayString(separator: separator, grouping: grouping),
        style: VxType.keyDigit.copyWith(fontSize: fontSize, color: fg),
      );
    }
    // The fraction and the power of ten are painted: without a label,
    // screen readers only got the equality sign.
    return Semantics(
      label: formatted.toDisplayString(
        separator: separator,
        grouping: grouping,
      ),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            equality,
            style: VxType.keyDigit.copyWith(fontSize: fontSize, color: fg),
          ),
          MathView(row: row, fontSize: fontSize, textColor: fg),
        ],
      ),
    );
  }

  /// Structure row for fraction/`×10ⁿ`, otherwise `null` (text).
  MathRow? _mathRow() {
    final f = formatted;
    final lead = f.negative ? [const CharNode('−')] : <MathNode>[];
    final fraction = f.fraction;
    if (fraction != null) {
      return MathRow([
        ...lead,
        FractionNode(
          whole: f.mixedWhole == null ? null : _digits(f.mixedWhole.toString()),
          numerator: _digits(fraction.$1.toString()),
          denominator: _digits(fraction.$2.toString()),
        ),
      ]);
    }
    final exponent = f.exponent;
    if (exponent != null) {
      final mantissa = StringBuffer(f.integerDigits);
      if (f.fractionDigits.isNotEmpty) {
        mantissa.write(separator);
        mantissa.write(f.fractionDigits);
      }
      final expText = exponent < 0
          ? '−${(-exponent).toString()}'
          : exponent.toString();
      return MathRow([
        ...lead,
        ..._digits(mantissa.toString()).nodes,
        SciExpNode(exponent: _digits(expText)),
      ]);
    }
    return null;
  }

  MathRow _digits(String text) => MathRow([
    for (final c in text.runes.map(String.fromCharCode)) CharNode(c),
  ]);
}
