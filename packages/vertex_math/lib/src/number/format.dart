import 'package:meta/meta.dart';

import 'rational.dart';
import 'value.dart';

/// Number formats (concept 10.5).
enum NumberFormatMode {
  /// Automatic: exact up to 12 digits, otherwise `≈`.
  auto,

  /// Fixed number of decimal places.
  fix,

  /// Scientific with n significant digits.
  sci,

  /// Engineering notation (exponent a multiple of 3).
  eng,
}

/// Representation for a single history entry (chosen by tap).
enum DisplayOverride {
  /// Force decimal.
  decimal,

  /// Force a fraction (only rational values with denominator ≠ 1).
  fraction,

  /// Whole number and proper fraction.
  mixedFraction,

  /// Decimal engineering notation, exponent as a multiple of three.
  engineering,
}

/// Settings for [Formatter].
@immutable
final class FormatSettings {
  /// Creates format settings.
  const FormatSettings({
    this.mode = NumberFormatMode.auto,
    this.digits = 6,
    this.separator = '.',
    this.grouping = true,
    this.preferFractions = false,
    this.radix = 10,
  }) : assert(digits >= 0 && digits <= 12),
       assert(separator == '.' || separator == ','),
       assert(radix == 2 || radix == 8 || radix == 10 || radix == 16);

  /// Format mode.
  final NumberFormatMode mode;

  /// Fix: decimal places; Sci/Eng: significant digits (0…12).
  final int digits;

  /// Decimal separator (already resolved: system/locale → character).
  final String separator;

  /// Digit grouping in the integer part (from 5 digits).
  final bool grouping;

  /// Prefer fractions (auto mode only).
  final bool preferFractions;

  /// Display base for integers (auto mode only, otherwise decimal).
  final int radix;
}

/// Structured formatted number (concept 10.5).
///
/// The UI assembles separator, grouping and the `×10ⁿ` layout from it;
/// [toDisplayString] returns the single-line form for tests, clipboard
/// and labels.
@immutable
final class FormattedNumber {
  /// Creates a formatted number.
  const FormattedNumber({
    required this.negative,
    required this.integerDigits,
    required this.fractionDigits,
    required this.exponent,
    required this.isExact,
    required this.fraction,
    this.radixSuffix,
    this.mixedWhole,
  });

  /// Sign (never set for zero).
  final bool negative;

  /// Integer part without grouping ("" for a fraction).
  final String integerDigits;

  /// Fractional part without separator ("" for a fraction / if there is none).
  final String fractionDigits;

  /// Power-of-ten exponent (`null` = no sci notation, also for a fraction).
  final int? exponent;

  /// Controls `=` (exact) vs. `≈` (rounded).
  final bool isExact;

  /// (numerator, denominator) for a fraction, otherwise `null`.
  /// Numerator ≥ 0, denominator > 0; the sign is in [negative].
  final (BigInt, BigInt)? fraction;

  /// Whole part for a mixed fraction.
  final BigInt? mixedWhole;

  /// Base suffix for non-decimal display (`₂`, `₈`, `₁₆`).
  final String? radixSuffix;

  /// `true` for a fraction.
  bool get isFraction => fraction != null;

  /// Single-line display form, e.g. `= 1.5`, `≈ 1.2676506×10³⁰`, `= 1/3`.
  ///
  /// The defaults match [FormatSettings] (separator `.`, grouping on).
  String toDisplayString({
    String separator = '.',
    bool grouping = true,
    bool includeEquality = true,
  }) {
    final buf = StringBuffer();
    if (includeEquality) buf.write(isExact ? '= ' : '≈ ');
    if (negative) buf.write('−');
    final f = fraction;
    if (f != null) {
      if (mixedWhole != null) {
        buf.write(_groupDigits(mixedWhole.toString(), grouping));
        buf.write(' ');
      }
      buf.write(_groupDigits(f.$1.toString(), grouping));
      buf.write('/');
      buf.write(_groupDigits(f.$2.toString(), grouping));
      return buf.toString();
    }
    // Base numbers without (decimal three-digit) grouping + suffix.
    buf.write(
      radixSuffix == null
          ? _groupDigits(integerDigits, grouping)
          : integerDigits,
    );
    if (radixSuffix != null) buf.write(radixSuffix);
    if (fractionDigits.isNotEmpty) {
      buf.write(separator);
      buf.write(fractionDigits);
    }
    if (exponent != null) {
      buf.write('×10');
      buf.write(_superscript(exponent!));
    }
    return buf.toString();
  }

  /// Groups [digits] in threes (U+2009, only from 5 digits).
  static String _groupDigits(String digits, bool grouping) {
    if (!grouping || digits.length < 5) return digits;
    final buf = StringBuffer();
    final offset = digits.length % 3;
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (i - offset) % 3 == 0) buf.write(' ');
      buf.write(digits[i]);
    }
    return buf.toString();
  }

  static String _superscript(int e) {
    const map = {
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
    };
    return e.toString().split('').map((c) => map[c]!).join();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FormattedNumber &&
          other.negative == negative &&
          other.integerDigits == integerDigits &&
          other.fractionDigits == fractionDigits &&
          other.exponent == exponent &&
          other.isExact == isExact &&
          other.fraction == fraction &&
          other.radixSuffix == radixSuffix &&
          other.mixedWhole == mixedWhole);

  @override
  int get hashCode => Object.hash(
    negative,
    integerDigits,
    fractionDigits,
    exponent,
    isExact,
    fraction,
    radixSuffix,
    mixedWhole,
  );

  @override
  String toString() => toDisplayString();
}

/// Formatter according to concept 10.5.
///
/// Rounding is half away from zero everywhere. `isExact` is set exactly
/// when the displayed digits represent the value completely.
abstract final class Formatter {
  /// Formats [v] with [settings].
  ///
  /// [maxSignificant] replaces the 12 in auto mode (for table/POIs).
  static FormattedNumber format(
    Value v,
    FormatSettings settings, {
    DisplayOverride? override,
    int maxSignificant = 12,
  }) {
    assert(maxSignificant >= 1);
    final negative = !v.isZero && _isNegative(v);
    if (override == DisplayOverride.engineering) {
      return _sciFromValue(
        v,
        negative,
        maxSignificant,
        engineering: true,
        pad: false,
      );
    }
    if ((override == DisplayOverride.fraction ||
            override == DisplayOverride.mixedFraction) &&
        v is RationalValue &&
        !v.isInteger) {
      final whole = v.num.abs() ~/ v.den;
      if (override == DisplayOverride.mixedFraction && whole > BigInt.zero) {
        return FormattedNumber(
          negative: negative,
          integerDigits: '',
          fractionDigits: '',
          exponent: null,
          isExact: true,
          mixedWhole: whole,
          fraction: (v.num.abs() % v.den, v.den),
        );
      }
      return _fraction(v, negative);
    }
    final forceDecimal = override == DisplayOverride.decimal;
    switch (settings.mode) {
      case NumberFormatMode.auto:
        return _auto(v, settings, negative, forceDecimal, maxSignificant);
      case NumberFormatMode.fix:
        return _fix(v, settings, negative);
      case NumberFormatMode.sci:
        return _sciMode(v, settings, negative, engineering: false);
      case NumberFormatMode.eng:
        return _sciMode(v, settings, negative, engineering: true);
    }
  }

  /// Short double formatting for error texts/labels: [sig] digits, `.`
  /// as the decimal separator, no grouping and no `=`/`≈`.
  ///
  /// Non-finite values result in `—` (concept 12.3: never display `NaN`
  /// or `Infinity` anywhere). Callers additionally guard themselves.
  static String formatDoubleSig(double v, int sig) {
    if (!v.isFinite) return '—';
    final f = format(
      RealValue(v == 0 ? 0.0 : v),
      const FormatSettings(),
      maxSignificant: sig,
    );
    return f.toDisplayString(
      separator: '.',
      grouping: false,
      includeEquality: false,
    );
  }

  static bool _isNegative(Value v) =>
      v is RationalValue ? v.isNegative : (v as RealValue).v.isNegative;

  static FormattedNumber _fraction(RationalValue v, bool negative) =>
      FormattedNumber(
        negative: negative,
        integerDigits: '',
        fractionDigits: '',
        exponent: null,
        isExact: true,
        fraction: (v.num.abs(), v.den),
      );

  // ------------------------------------------------------------- auto mode ---

  static FormattedNumber _auto(
    Value v,
    FormatSettings s,
    bool negative,
    bool forceDecimal,
    int maxSig,
  ) {
    if (v is RationalValue) {
      if (v.isInteger) {
        // Non-decimal base (auto mode only, integers only); the decimal
        // override shows the decimal number even then.
        if (s.radix != 10 && !forceDecimal) {
          return _based(v, negative, s.radix);
        }
        final digits = v.num.abs().toString();
        if (digits.length <= 15) {
          return FormattedNumber(
            negative: negative,
            integerDigits: digits,
            fractionDigits: '',
            exponent: null,
            isExact: true,
            fraction: null,
          );
        }
        return _sciFromIntDigits(digits, negative, 10, pad: false);
      }
      // Rule 3 before rule 2 (settled by B.2: −0.5 with fractions on → −1/2).
      if (!forceDecimal && s.preferFractions && v.den <= BigInt.from(1000000)) {
        return _fraction(v, negative);
      }
      final gen = _rationalDigits(v, maxSig);
      if (gen.terminated && gen.sig.length <= maxSig) {
        if (gen.exp10 >= -5 && gen.exp10 <= 12) {
          return _plain(gen.sig, gen.exp10, negative, true, trimZeros: true);
        }
        return _sciRender(gen.sig, gen.exp10, negative, true, pad: false);
      }
      return _autoRounded(
        gen.sig,
        gen.exp10,
        negative,
        maxSig,
        (sig) => _rationalDigits(v, sig),
      );
    }
    final d = (v as RealValue).v;
    final gen = _realDigits(d, maxSig);
    return _autoRounded(
      gen.sig,
      gen.exp10,
      negative,
      maxSig,
      (sig) => _realDigits(d, sig),
    );
  }

  /// Approximate auto format of the digits [sig] × 10^[exp10] (value =
  /// 0.S × 10^E): rounded to [maxSig] digits in plain notation, or to at
  /// most 10 digits in sci notation outside 10⁻⁵…10¹². [digits]
  /// generates the digits again for the shorter sci rounding.
  static FormattedNumber _autoRounded(
    String sig,
    int exp10,
    bool negative,
    int maxSig,
    ({String sig, int exp10, bool terminated}) Function(int sig) digits,
  ) {
    final rounded = _roundHalfAway(sig, maxSig);
    final plainExp = exp10 + (rounded.carryOut ? 1 : 0);
    if (plainExp >= -5 && plainExp <= 12) {
      return _plain(rounded.digits, plainExp, negative, false, trimZeros: true);
    }
    final sciSig = maxSig <= 10 ? maxSig : 10;
    final fresh = digits(sciSig);
    final r2 = _roundHalfAway(fresh.sig, sciSig);
    return _sciRender(
      _trimZeros(r2.digits),
      fresh.exp10 + (r2.carryOut ? 1 : 0),
      negative,
      false,
      pad: false,
    );
  }

  /// Integer in [radix] (2/8/16, upper case, with suffix, exact).
  static FormattedNumber _based(RationalValue v, bool negative, int radix) {
    final suffix = switch (radix) {
      2 => '₂',
      8 => '₈',
      _ => '₁₆',
    };
    return FormattedNumber(
      negative: negative,
      integerDigits: v.num.abs().toRadixString(radix).toUpperCase(),
      fractionDigits: '',
      exponent: null,
      isExact: true,
      fraction: null,
      radixSuffix: suffix,
    );
  }

  // ----------------------------------------------------------------- fix mode ---

  static FormattedNumber _fix(Value v, FormatSettings s, bool negative) {
    final n = s.digits;
    final overThreshold = v is RationalValue
        ? (v.num.abs() ~/ v.den) >= Rational.pow10(15)
        : (v as RealValue).v.abs() >= 1e15;
    if (overThreshold) {
      return _sciFromValue(v, negative, n + 1, engineering: false, pad: true);
    }
    if (v is RationalValue) {
      final gen = _fixDigitsRational(v, n);
      final rounded = _roundHalfAway(gen.frac, n);
      var intStr = gen.intPart;
      if (rounded.carryOut) {
        intStr = (BigInt.parse(intStr) + BigInt.one).toString();
      }
      final exact = gen.terminated && gen.frac[n] == '0';
      final fracStr = rounded.carryOut ? '0' * n : rounded.digits;
      return FormattedNumber(
        negative: negative && !_allZero(intStr, fracStr),
        integerDigits: intStr,
        fractionDigits: fracStr,
        exponent: null,
        isExact: exact,
        fraction: null,
      );
    }
    final d = (v as RealValue).v;
    if (d == 0) {
      return FormattedNumber(
        negative: false,
        integerDigits: '0',
        fractionDigits: '0' * n,
        exponent: null,
        isExact: false,
        fraction: null,
      );
    }
    final probe = _realDigits(d, 3);
    final need = (probe.exp10 > 0 ? probe.exp10 : 0) + n + 1;
    final gen = _realDigits(d, need);
    // gen.sig always has need+3 digits (toStringAsPrecision), so the
    // slice without padding is enough.
    final all = gen.sig;
    if (gen.exp10 > 0) {
      final intStr = all.substring(0, gen.exp10);
      final frac = all.substring(gen.exp10, gen.exp10 + n + 1);
      final rounded = _roundHalfAway(frac, n);
      return FormattedNumber(
        negative: negative,
        integerDigits: rounded.carryOut
            ? (BigInt.parse(intStr) + BigInt.one).toString()
            : intStr,
        fractionDigits: rounded.carryOut ? '0' * n : rounded.digits,
        exponent: null,
        isExact: false,
        fraction: null,
      );
    } else {
      final frac = '${'0' * -gen.exp10}$all';
      final padded = frac.padRight(n + 1, '0').substring(0, n + 1);
      final rounded = _roundHalfAway(padded, n);
      final intStr = rounded.carryOut ? '1' : '0';
      final fracStr = rounded.carryOut ? '0' * n : rounded.digits;
      return FormattedNumber(
        negative: negative && !_allZero(intStr, fracStr),
        integerDigits: intStr,
        fractionDigits: fracStr,
        exponent: null,
        isExact: false,
        fraction: null,
      );
    }
  }

  /// `true` if all rounded digits are 0: then the sign is dropped
  /// (−0.001 with Fix 2 is "0.00", not "−0.00").
  static bool _allZero(String intStr, String fracStr) =>
      !'$intStr$fracStr'.contains(RegExp('[1-9]'));

  // ------------------------------------------------------------- sci/eng mode ---

  static FormattedNumber _sciMode(
    Value v,
    FormatSettings s,
    bool negative, {
    required bool engineering,
  }) {
    final sig = s.digits < 1 ? 1 : s.digits;
    return _sciFromValue(v, negative, sig, engineering: engineering, pad: true);
  }

  static FormattedNumber _sciFromValue(
    Value v,
    bool negative,
    int sig, {
    required bool engineering,
    required bool pad,
  }) {
    if (v is RationalValue && v.isInteger) {
      final digits = v.num.abs().toString();
      final trimmed = _trimZeros(digits);
      if (trimmed.length <= sig) {
        return _sciRender(
          trimmed,
          digits.length,
          negative,
          true,
          pad: pad,
          sig: sig,
          engineering: engineering,
        );
      }
      final r = _roundHalfAway(digits, sig);
      return _sciRender(
        // Without padding, rounded zeros go like for non-integers.
        pad ? r.digits : _trimZeros(r.digits),
        digits.length + (r.carryOut ? 1 : 0),
        negative,
        false,
        pad: pad,
        sig: sig,
        engineering: engineering,
      );
    }
    final gen = v is RationalValue
        ? _rationalDigits(v, sig)
        : _realDigits((v as RealValue).v, sig);
    final exact = v is RationalValue && gen.terminated && gen.sig.length <= sig;
    final r = exact
        ? (digits: gen.sig, carryOut: false)
        : _roundHalfAway(gen.sig, sig);
    return _sciRender(
      exact ? r.digits : _trimZeros(r.digits),
      gen.exp10 + (r.carryOut ? 1 : 0),
      negative,
      exact,
      pad: pad,
      sig: sig,
      engineering: engineering,
    );
  }

  static FormattedNumber _sciFromIntDigits(
    String digits,
    bool negative,
    int sig, {
    required bool pad,
  }) {
    final trimmed = _trimZeros(digits);
    if (trimmed.length <= sig) {
      return _sciRender(trimmed, digits.length, negative, true, pad: pad);
    }
    final r = _roundHalfAway(digits, sig);
    return _sciRender(
      _trimZeros(r.digits),
      digits.length + (r.carryOut ? 1 : 0),
      negative,
      false,
      pad: pad,
    );
  }

  // ---------------------------------------------------------- building blocks ---

  /// Decimal representation without exponent from (S, E): value = 0.S × 10^E.
  static FormattedNumber _plain(
    String s,
    int e,
    bool negative,
    bool exact, {
    required bool trimZeros,
  }) {
    String intPart;
    String fracPart;
    if (s == '0') {
      intPart = '0';
      fracPart = '';
    } else if (e <= 0) {
      intPart = '0';
      fracPart = '${'0' * -e}$s';
    } else if (s.length >= e) {
      intPart = s.substring(0, e);
      fracPart = s.substring(e);
    } else {
      intPart = '$s${'0' * (e - s.length)}';
      fracPart = '';
    }
    if (trimZeros) {
      while (fracPart.isNotEmpty && fracPart.endsWith('0')) {
        fracPart = fracPart.substring(0, fracPart.length - 1);
      }
    }
    return FormattedNumber(
      negative: negative,
      integerDigits: intPart,
      fractionDigits: fracPart,
      exponent: null,
      isExact: exact,
      fraction: null,
    );
  }

  /// Sci/Eng representation from (S, E).
  static FormattedNumber _sciRender(
    String s,
    int e,
    bool negative,
    bool exact, {
    required bool pad,
    int sig = 10,
    bool engineering = false,
  }) {
    if (s == '0') {
      return FormattedNumber(
        negative: false,
        integerDigits: '0',
        fractionDigits: pad ? '0' * (sig - 1) : '',
        exponent: 0,
        isExact: exact,
        fraction: null,
      );
    }
    if (!engineering) {
      var frac = s.substring(1);
      if (pad) frac = frac.padRight(sig - 1, '0');
      return FormattedNumber(
        negative: negative,
        integerDigits: s[0],
        fractionDigits: frac,
        exponent: e - 1,
        isExact: exact,
        fraction: null,
      );
    }
    var exp3 = (e - 1) ~/ 3 * 3;
    if ((e - 1) % 3 != 0 && e - 1 < 0) exp3 -= 3;
    final intLen = e - exp3;
    var intPart = s.length >= intLen
        ? s.substring(0, intLen)
        : s.padRight(intLen, '0');
    if (intPart.isEmpty) intPart = '0';
    var frac = s.length > intLen ? s.substring(intLen) : '';
    if (pad) frac = frac.padRight(sig - intLen, '0');
    return FormattedNumber(
      negative: negative,
      integerDigits: intPart,
      fractionDigits: frac,
      exponent: exp3,
      isExact: exact,
      fraction: null,
    );
  }

  /// Rounds [s] (digits, leading digit ≠ 0 except "0") half away from
  /// zero to [keep] digits. [s] must have at least [keep]+1 digits if it
  /// is shortened.
  static ({String digits, bool carryOut}) _roundHalfAway(String s, int keep) {
    if (s.length <= keep) return (digits: s, carryOut: false);
    if (keep <= 0) {
      final up = s[0].compareTo('5') >= 0;
      return (digits: '', carryOut: up);
    }
    final guard = s[keep];
    if (guard.compareTo('5') < 0) {
      return (digits: s.substring(0, keep), carryOut: false);
    }
    final bumped = BigInt.parse(s.substring(0, keep)) + BigInt.one;
    final bumpedStr = bumped.toString();
    if (bumpedStr.length > keep) {
      return (digits: '1${'0' * (keep - 1)}', carryOut: true);
    }
    return (digits: bumpedStr.padLeft(keep, '0'), carryOut: false);
  }

  static String _trimZeros(String s) {
    var end = s.length;
    while (end > 1 && s[end - 1] == '0') {
      end--;
    }
    return s.substring(0, end);
  }

  /// Decimal digits of a rational number: [sig]+1 significant digits
  /// (including a guard digit), unless the expansion terminates earlier.
  static ({String sig, int exp10, bool terminated}) _rationalDigits(
    RationalValue v,
    int sig,
  ) {
    final num = v.num.abs();
    final den = v.den;
    final intStr = (num ~/ den).toString();
    var rem = num % den;
    final buf = StringBuffer(intStr);
    while (rem != BigInt.zero && _sigLen(buf) < sig + 1) {
      rem *= BigInt.from(10);
      final d = rem ~/ den;
      rem %= den;
      buf.write(d.toString());
    }
    final all = buf.toString();
    final terminated = rem == BigInt.zero;
    var e = intStr.length;
    var i = 0;
    while (i < all.length && all[i] == '0') {
      i++;
      e--;
    }
    if (i == all.length) return (sig: '0', exp10: 0, terminated: true);
    return (sig: all.substring(i), exp10: e, terminated: terminated);
  }

  /// Number of significant digits in the buffer (without leading zeros).
  static int _sigLen(StringBuffer buf) {
    final s = buf.toString();
    var i = 0;
    while (i < s.length && s[i] == '0') {
      i++;
    }
    return s.length - i;
  }

  /// Decimal digits of a double: [sig]+3 digits (guard digits against
  /// double rounding), the caller rounds to [sig] itself.
  /// `terminated` is always `false` (doubles are approximations).
  ///
  /// A double only carries ~17 significant digits (and
  /// `toStringAsPrecision` allows at most 21): beyond that, zeros are
  /// padded.
  static ({String sig, int exp10, bool terminated}) _realDigits(
    double d,
    int sig,
  ) {
    final want = sig + 3;
    final s = d.abs().toStringAsPrecision(want > 17 ? 17 : want);
    var mant = s;
    var e10 = 0;
    final eIdx = s.indexOf('e');
    if (eIdx >= 0) {
      mant = s.substring(0, eIdx);
      e10 = int.parse(s.substring(eIdx + 1));
    }
    final dot = mant.indexOf('.');
    final intLen = dot < 0 ? mant.length : dot;
    final all = dot < 0 ? mant : mant.replaceFirst('.', '');
    var e = intLen + e10;
    var i = 0;
    while (i < all.length && all[i] == '0') {
      i++;
      e--;
    }
    if (i == all.length) return (sig: '0', exp10: 0, terminated: false);
    return (
      sig: all.substring(i).padRight(want, '0'),
      exp10: e,
      terminated: false,
    );
  }

  /// Fix representation of a rational number: integer part + [n]+1
  /// fractional digits.
  static ({String intPart, String frac, bool terminated}) _fixDigitsRational(
    RationalValue v,
    int n,
  ) {
    final num = v.num.abs();
    final den = v.den;
    final intStr = (num ~/ den).toString();
    var rem = num % den;
    final buf = StringBuffer();
    while (rem != BigInt.zero && buf.length < n + 1) {
      rem *= BigInt.from(10);
      final d = rem ~/ den;
      rem %= den;
      buf.write(d.toString());
    }
    while (buf.length < n + 1) {
      buf.write('0');
    }
    return (
      intPart: intStr,
      frac: buf.toString(),
      terminated: rem == BigInt.zero,
    );
  }
}
