import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Region of the device for number formats. The UI is English only, but
/// the decimal separator "System" still follows the device: a German or
/// French device shows `1,5`.
Locale? regionLocaleOf(BuildContext context) =>
    View.maybeOf(context)?.platformDispatcher.locale;

/// Locale tag for date formats of the device region.
///
/// `intl` only knows the regions whose date data is loaded; any other
/// device language (Maltese, Luxembourgish, Hausa …) and a missing
/// locale fall back to `en` instead of throwing.
String dateLocaleTag(Locale? locale) {
  const fallback = 'en';
  if (locale == null) return fallback;
  try {
    return Intl.verifiedLocale(
          locale.toString(),
          DateFormat.localeExists,
          onFailure: (_) => fallback,
        ) ??
        fallback;
  } on Object {
    // Date data not loaded at all (no localization delegate).
    return fallback;
  }
}

final Map<String, String> _regionSeparators = {};

/// Decimal separator of the device region: `,` or `.` (concept 10.14).
///
/// Taken from the number symbols of `intl`. Unknown regions and a
/// missing locale use the point; the Arabic decimal sign counts as a
/// comma, because the app only writes these two.
String regionDecimalSeparator(Locale? locale) {
  if (locale == null) return '.';
  return _regionSeparators.putIfAbsent(locale.toString(), () {
    try {
      final tag = Intl.verifiedLocale(
        locale.toString(),
        NumberFormat.localeExists,
        onFailure: (_) => 'en',
      );
      final symbol = NumberFormat.decimalPattern(tag).symbols.DECIMAL_SEP;
      return symbol == ',' || symbol == '٫' ? ',' : '.';
    } on Object {
      return '.';
    }
  });
}
