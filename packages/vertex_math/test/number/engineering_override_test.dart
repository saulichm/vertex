import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  test('ENG shows powers of a thousand without unnecessary zeros', () {
    for (final (value, integer, decimals, exponent) in [
      (RationalValue.fromInt(14500), '14', '5', 3),
      (RationalValue(BigInt.from(12), BigInt.from(100000)), '120', '', -6),
      (RationalValue.fromInt(0), '0', '', 0),
    ]) {
      final formatted = Formatter.format(
        value,
        const FormatSettings(),
        override: DisplayOverride.engineering,
      );
      expect(formatted.integerDigits, integer);
      expect(formatted.fractionDigits, decimals);
      expect(formatted.exponent, exponent);
      expect(formatted.isExact, isTrue);
    }
  });

  test(
    'ENG stays decimal and does not override the precision of the value',
    () {
      final value = RationalValue(BigInt.from(-7), BigInt.from(3));
      final formatted = Formatter.format(
        value,
        const FormatSettings(mode: NumberFormatMode.fix, digits: 2, radix: 16),
        override: DisplayOverride.engineering,
      );
      expect(formatted.negative, isTrue);
      expect(formatted.integerDigits, '2');
      expect(formatted.fractionDigits, '33333333333');
      expect(formatted.exponent, 0);
      expect(formatted.radixSuffix, isNull);
      expect(formatted.isExact, isFalse);
      expect(value, RationalValue(BigInt.from(-7), BigInt.from(3)));
    },
  );

  test('ENG drops the trailing zeros of a rounded integer', () {
    for (final (digits, integer, decimals, exponent) in [
      ('1000000000000001', '1', '', 15),
      ('9999999999995', '10', '', 12),
      ('1234567890123456', '1', '23456789012', 15),
    ]) {
      final formatted = Formatter.format(
        RationalValue(BigInt.parse(digits), BigInt.one),
        const FormatSettings(),
        override: DisplayOverride.engineering,
      );
      expect(formatted.integerDigits, integer);
      expect(formatted.fractionDigits, decimals);
      expect(formatted.exponent, exponent);
      expect(formatted.isExact, isFalse);
    }
  });

  test('the whole part of a mixed fraction is grouped like other digits', () {
    final formatted = Formatter.format(
      RationalValue(BigInt.from(24691), BigInt.two),
      const FormatSettings(),
      override: DisplayOverride.mixedFraction,
    );
    expect(formatted.toDisplayString(), '= 12\u2009345 1/2');
    expect(formatted.toDisplayString(grouping: false), '= 12345 1/2');
  });
}
