import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// Appendix B.2: formatting, plus formatter unit tests.
void main() {
  FormattedNumber fmt(
    Value v, {
    NumberFormatMode mode = NumberFormatMode.auto,
    int digits = 6,
    bool preferFractions = false,
    DisplayOverride? override,
    int maxSignificant = 12,
  }) => Formatter.format(
    v,
    FormatSettings(
      mode: mode,
      digits: digits,
      separator: ',',
      preferFractions: preferFractions,
    ),
    override: override,
    maxSignificant: maxSignificant,
  );

  RationalValue rat(String literal) => RationalValue.parse(literal);

  group('B.2 formatting', () {
    test('Fix 2', () {
      // Grouping only from 5 digits (rule text over the B.2 cell).
      final f = fmt(rat('1234.5'), mode: NumberFormatMode.fix, digits: 2);
      expect(f.toDisplayString(separator: ','), '= 1234,50');
    });
    test('Auto small', () {
      expect(
        fmt(rat('0.000123')).toDisplayString(separator: ','),
        '= 0,000123',
      );
    });
    test('Auto very small → sci', () {
      expect(
        fmt(rat('0.0000001234')).toDisplayString(separator: ','),
        '= 1,234×10⁻⁷',
      );
    });
    test('Eng 3', () {
      final f = fmt(rat('12345'), mode: NumberFormatMode.eng, digits: 3);
      expect(f.toDisplayString(separator: ','), '≈ 12,3×10³');
    });
    test('fractions on: −1/2', () {
      final f = fmt(rat('-0.5'), preferFractions: true);
      expect(f.toDisplayString(separator: ','), '= −1/2');
      expect(f.isFraction, isTrue);
      expect(f.fraction, (BigInt.one, BigInt.two));
      expect(f.negative, isTrue);
    });
  });

  group('auto mode', () {
    test('integers up to 15 digits written out', () {
      expect(
        fmt(rat('123456789012345')).toDisplayString(separator: ','),
        '= 123 456 789 012 345',
      );
      expect(
        fmt(rat('1234567890123456')).toDisplayString(separator: ','),
        '≈ 1,23456789×10¹⁵',
      );
    });
    test('finite decimals exact', () {
      expect(fmt(rat('2.5')).toDisplayString(separator: ','), '= 2,5');
      expect(
        fmt(rat('0.0078125')).toDisplayString(separator: ','),
        '= 0,0078125',
      );
    });
    test('plain/sci boundary at the bottom', () {
      expect(
        fmt(rat('0.000001')).toDisplayString(separator: ','),
        '= 0,000001',
      );
      expect(fmt(rat('0.0000009')).toDisplayString(separator: ','), '= 9×10⁻⁷');
    });
    test('plain/sci boundary at the top', () {
      expect(
        fmt(rat('999999999999')).toDisplayString(separator: ','),
        '= 999 999 999 999',
      );
      // Integers ≤ 15 digits stay written out (rule 1).
      expect(
        fmt(rat('1000000000000')).toDisplayString(separator: ','),
        '= 1 000 000 000 000',
      );
      expect(
        fmt(rat('1000000000000.5')).toDisplayString(separator: ','),
        '≈ 1×10¹²',
      );
    });
    test('rounding half away from zero', () {
      expect(
        fmt(rat('2.5'), maxSignificant: 1).toDisplayString(separator: ','),
        '≈ 3',
      );
      expect(
        fmt(rat('-2.5'), maxSignificant: 1).toDisplayString(separator: ','),
        '≈ −3',
      );
      expect(
        fmt(rat('0.125'), maxSignificant: 2).toDisplayString(separator: ','),
        '≈ 0,13',
      );
    });
    test('no negative zero result', () {
      expect(fmt(RealValue(-0.0)).toDisplayString(separator: ','), '≈ 0');
      expect(fmt(rat('0')).toDisplayString(separator: ','), '= 0');
    });
    test('grouping only from 5 digits', () {
      expect(fmt(rat('1234')).toDisplayString(separator: ','), '= 1234');
      expect(fmt(rat('12345')).toDisplayString(separator: ','), '= 12 345');
    });
    test('fractions only for denominators ≤ 10^6', () {
      final big = fmt(rat('0.0000001'), preferFractions: true);
      expect(big.isFraction, isFalse);
      expect(big.toDisplayString(separator: ','), '= 1×10⁻⁷');
    });
    test('override decimal forces decimal', () {
      final f = fmt(
        rat('0.5'),
        preferFractions: true,
        override: DisplayOverride.decimal,
      );
      expect(f.toDisplayString(separator: ','), '= 0,5');
    });
  });

  group('auto mode with many digits', () {
    test('maxSignificant ≥ 19 does not throw', () {
      final f = fmt(RealValue(1 / 3), maxSignificant: 19);
      expect(
        f.toDisplayString(separator: ','),
        startsWith('≈ 0,3333333333333333'),
      );
    });
  });

  group('fix mode', () {
    test('0 decimal places rounds', () {
      final f = fmt(rat('1234.5'), mode: NumberFormatMode.fix, digits: 0);
      expect(f.toDisplayString(separator: ','), '≈ 1235');
    });
    test('carry into the integer part', () {
      final f = fmt(rat('999.99'), mode: NumberFormatMode.fix, digits: 1);
      expect(f.toDisplayString(separator: ','), '≈ 1000,0');
    });
    test('from 1e15 sci with n+1 digits', () {
      final f = fmt(
        rat('1000000000000000'),
        mode: NumberFormatMode.fix,
        digits: 2,
      );
      expect(f.toDisplayString(separator: ','), '= 1,00×10¹⁵');
    });
    test('real below the threshold', () {
      final f = fmt(RealValue(0.125), mode: NumberFormatMode.fix, digits: 2);
      expect(f.toDisplayString(separator: ','), '≈ 0,13');
    });
    test('many digits without a RangeError (a double has ~17 digits)', () {
      final a = fmt(RealValue(1.5e11), mode: NumberFormatMode.fix, digits: 6);
      expect(a.toDisplayString(separator: ','), '≈ 150 000 000 000,000000');
      final b = fmt(
        RealValue(123456.7),
        mode: NumberFormatMode.fix,
        digits: 12,
      );
      expect(b.toDisplayString(separator: ','), '≈ 123 456,700000000000');
    });
    test('rounded to zero without a sign', () {
      final a = fmt(RealValue(-0.001), mode: NumberFormatMode.fix, digits: 2);
      expect(a.toDisplayString(separator: ','), '≈ 0,00');
      final b = fmt(rat('-0.001'), mode: NumberFormatMode.fix, digits: 2);
      expect(b.toDisplayString(separator: ','), '≈ 0,00');
      final c = fmt(RealValue(-0.006), mode: NumberFormatMode.fix, digits: 2);
      expect(c.toDisplayString(separator: ','), '≈ −0,01');
    });
  });

  group('sci/eng mode', () {
    test('sci always shows the exponent', () {
      final f = fmt(rat('5'), mode: NumberFormatMode.sci, digits: 3);
      expect(f.toDisplayString(separator: ','), '= 5,00×10⁰');
    });
    test('sci rounds to n digits', () {
      final f = fmt(rat('12345'), mode: NumberFormatMode.sci, digits: 3);
      expect(f.toDisplayString(separator: ','), '≈ 1,23×10⁴');
    });
    test('eng exponent is a multiple of 3', () {
      final f = fmt(rat('0.00123'), mode: NumberFormatMode.eng, digits: 3);
      expect(f.toDisplayString(separator: ','), '= 1,23×10⁻³');
      final f2 = fmt(RealValue(1.23e-7), mode: NumberFormatMode.eng, digits: 3);
      expect(f2.toDisplayString(separator: ','), '≈ 123×10⁻⁹');
    });
    test('zero in sci/eng', () {
      final f = fmt(rat('0'), mode: NumberFormatMode.sci, digits: 3);
      expect(f.toDisplayString(separator: ','), '= 0,00×10⁰');
      final g = fmt(rat('0'), mode: NumberFormatMode.eng, digits: 2);
      expect(g.toDisplayString(separator: ','), '= 0,0×10⁰');
    });
    test('n=0 is clamped to 1 digit', () {
      final f = fmt(rat('12345'), mode: NumberFormatMode.sci, digits: 0);
      expect(f.toDisplayString(separator: ','), '≈ 1×10⁴');
    });
  });

  group('formatDoubleSig', () {
    test('compact doubles', () {
      expect(Formatter.formatDoubleSig(1.5, 6), '1.5');
      expect(Formatter.formatDoubleSig(90.0, 6), '90');
      expect(Formatter.formatDoubleSig(0.3333333333333333, 6), '0.333333');
    });

    test('non-finite becomes a dash (12.3)', () {
      expect(Formatter.formatDoubleSig(double.nan, 6), '—');
      expect(Formatter.formatDoubleSig(double.infinity, 6), '—');
      expect(Formatter.formatDoubleSig(double.negativeInfinity, 6), '—');
    });
  });

  group('display base', () {
    String show(Value v, int radix) => Formatter.format(
      v,
      FormatSettings(separator: '.', radix: radix),
    ).toDisplayString(separator: '.', includeEquality: false);

    test('integers with a suffix', () {
      final v = RationalValue.fromInt(255);
      expect(show(v, 2), '11111111₂');
      expect(show(v, 8), '377₈');
      expect(show(v, 10), '255');
      expect(show(v, 16), 'FF₁₆');
      expect(show(RationalValue.fromInt(0), 16), '0₁₆');
      expect(show(RationalValue.fromInt(-42), 16), '−2A₁₆');
    });

    test('large numbers complete and without grouping', () {
      final v = RationalValue(BigInt.two.pow(100), BigInt.one);
      final s = show(v, 2);
      expect(s, hasLength(101 + 1));
      expect(s.endsWith('₂'), isTrue);
      expect(s.contains(' '), isFalse);
      expect(s.contains(' '), isFalse);
    });

    test('fractions and reals stay decimal', () {
      expect(
        show(RationalValue(BigInt.one, BigInt.from(3)), 16),
        '0.333333333333',
      );
      expect(show(RealValue(255.0), 16), '255');
      expect(show(RealValue(0.5), 2), '0.5');
    });

    test('fix/sci ignore the base', () {
      final v = RationalValue.fromInt(255);
      final fix = Formatter.format(
        v,
        const FormatSettings(mode: NumberFormatMode.fix, digits: 1, radix: 16),
      ).toDisplayString(separator: '.', includeEquality: false);
      expect(fix, '255.0');
      final sci = Formatter.format(
        v,
        const FormatSettings(mode: NumberFormatMode.sci, digits: 2, radix: 2),
      ).toDisplayString(separator: '.', includeEquality: false);
      expect(sci, '2.6×10²');
    });
  });

  test('toDisplayString defaults match FormatSettings', () {
    final f = Formatter.format(
      RationalValue.parse('12345.5'),
      const FormatSettings(),
    );
    expect(f.toDisplayString(), '= 12\u2009345.5');
    expect('$f', '= 12\u2009345.5');
  });

  group('approximate values and few digits', () {
    test('real auto sci', () {
      expect(
        fmt(RealValue(1.234e-8)).toDisplayString(separator: ','),
        '≈ 1,234×10⁻⁸',
      );
    });

    test('real fix', () {
      expect(
        fmt(
          RealValue(0),
          mode: NumberFormatMode.fix,
          digits: 2,
        ).toDisplayString(separator: ','),
        '≈ 0,00',
      );
      expect(
        fmt(
          RealValue(1234.5678),
          mode: NumberFormatMode.fix,
          digits: 2,
        ).toDisplayString(separator: ','),
        '≈ 1234,57',
      );
      expect(
        fmt(
          RealValue(0.999),
          mode: NumberFormatMode.fix,
          digits: 0,
        ).toDisplayString(separator: ','),
        '≈ 1',
      );
    });

    test('auto with few digits pads', () {
      expect(
        fmt(rat('31415.9'), maxSignificant: 1).toDisplayString(separator: ','),
        '≈ 30 000',
      );
    });

    test('eng with one digit', () {
      expect(
        fmt(
          rat('12345'),
          mode: NumberFormatMode.eng,
          digits: 1,
        ).toDisplayString(separator: ','),
        '≈ 10×10³',
      );
    });

    test('real fix with a carry across the power of ten', () {
      final f = Formatter.format(
        RealValue(999.99),
        const FormatSettings(
          mode: NumberFormatMode.fix,
          digits: 1,
          separator: ',',
        ),
      );
      expect(f.toDisplayString(separator: ','), '≈ 1000,0');
    });
  });
}
