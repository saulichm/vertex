import 'dart:math' as math;

/// Canonical number for a numeric field (range, table): bound [v] of a range of width
/// [span], rounded to a millionth of the span.
///
/// More digits are noise from the pan/zoom position (`−28.2347222222`)
/// and hard to overwrite. The digits count relative to the span, not to
/// the value: zoomed in far from the origin, both bounds would otherwise
/// round to the same number. Plain decimals where they stay short,
/// otherwise `1.5e47` (shown as `1.5×10⁴⁷`, see [displayRangeBound]).
String formatRangeBound(double v, double span) {
  if (v == 0 || !v.isFinite) return '0';
  var digits = 6;
  if (span > 0 && span.isFinite) {
    final extra = (math.log(v.abs() / span) / math.ln10).ceil();
    digits = (6 + extra).clamp(6, 15);
  }
  final rounded = double.parse(v.toStringAsPrecision(digits));
  final a = rounded.abs();
  if (a >= 1e-9 && a < 1e15) {
    // Exactly the decimals the significant digits imply (more would
    // print the binary representation error).
    final magnitude = (math.log(a) / math.ln10).floor();
    final decimals = (digits - 1 - magnitude).clamp(0, 20);
    return _trimZeros(rounded.toStringAsFixed(decimals));
  }
  final raw = rounded.toStringAsExponential(digits - 1);
  final eIndex = raw.indexOf('e');
  final exponent = raw.substring(eIndex + 1).replaceAll('+', '');
  return '${_trimZeros(raw.substring(0, eIndex))}e$exponent';
}

String _trimZeros(String number) {
  if (!number.contains('.')) return number;
  return number.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
}

/// Canonical → display: typographic minus, local [separator] and
/// `×10ⁿ` instead of the `e` notation (as in the rest of the UI).
String displayRangeBound(String canonical, String separator) {
  final eIndex = canonical.indexOf('e');
  final mantissa = eIndex < 0 ? canonical : canonical.substring(0, eIndex);
  final shown = mantissa.replaceAll('-', '−').replaceAll('.', separator);
  if (eIndex < 0) return shown;
  const superscripts = {
    '0': '⁰',
    '1': '¹',
    '2': '²',
    '3': '³',
    '4': '⁴',
    '5': '⁵',
    '6': '⁶',
    '7': '⁷',
    '8': '⁸',
    '9': '⁹',
    '-': '⁻',
    '+': '',
  };
  final exponent = canonical
      .substring(eIndex + 1)
      .split('')
      .map((c) => superscripts[c] ?? '')
      .join();
  return '$shown×10$exponent';
}

/// Full double in linear form (shortest round-trip representation).
String fullDouble(double v, String separator) {
  final s = v.abs() < 1e15 && v == v.truncateToDouble()
      ? v.truncate().toString()
      : v.toString();
  return s.replaceAll('.', separator);
}
