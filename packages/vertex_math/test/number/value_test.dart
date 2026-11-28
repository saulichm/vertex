import 'package:test/test.dart';
import 'package:vertex_math/src/number/ops.dart';
import 'package:vertex_math/src/number/rational.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  group('RationalValue', () {
    test('reduces and normalizes', () {
      expect(
        RationalValue(BigInt.from(2), BigInt.from(4)),
        RationalValue(BigInt.one, BigInt.two),
      );
      expect(
        RationalValue(BigInt.from(1), BigInt.from(-2)),
        RationalValue(-BigInt.one, BigInt.two),
      );
      expect(
        RationalValue(BigInt.zero, BigInt.from(5)),
        RationalValue.fromInt(0),
      );
    });

    test('denominator 0 throws', () {
      expect(() => RationalValue(BigInt.one, BigInt.zero), throwsArgumentError);
    });

    test('parse', () {
      expect(RationalValue.parse('2'), RationalValue.fromInt(2));
      expect(
        RationalValue.parse('-2.5'),
        RationalValue(-BigInt.from(5), BigInt.two),
      );
      expect(RationalValue.parse('1.5E3'), RationalValue.fromInt(1500));
      expect(
        RationalValue.parse('1E-7'),
        RationalValue(BigInt.one, BigInt.from(10000000)),
      );
      expect(
        RationalValue.parse('1,5'),
        RationalValue(BigInt.from(3), BigInt.two),
      );
      expect(RationalValue.parse('.5'), RationalValue(BigInt.one, BigInt.two));
      expect(RationalValue.parse('5.'), RationalValue.fromInt(5));
      expect(RationalValue.parse('+3'), RationalValue.fromInt(3));
      expect(RationalValue.parse('−3'), RationalValue.fromInt(-3));
      expect(() => RationalValue.parse('1.2,3'), throwsFormatException);
      expect(() => RationalValue.parse(''), throwsFormatException);
      expect(() => RationalValue.parse('abc'), throwsFormatException);
    });

    test('reciprocal', () {
      expect(
        RationalValue(BigInt.from(2), BigInt.from(3)).reciprocal,
        RationalValue(BigInt.from(3), BigInt.two),
      );
      expect(() => RationalValue.fromInt(0).reciprocal, throwsStateError);
    });
  });

  group('RationalValue.toDouble', () {
    test('numerator and denominator beyond 2^1024', () {
      final n = (BigInt.from(3) << 1100) + BigInt.one;
      final d = BigInt.from(2) << 1100;
      expect(RationalValue(n, d).toDouble, 1.5);
      expect(RationalValue(-n, d).toDouble, -1.5);
      expect(
        RationalValue(BigInt.one << 2000, BigInt.one).toDouble,
        double.infinity,
      );
      expect(RationalValue(BigInt.one, BigInt.one << 1074).toDouble, 4.9e-324);
      expect(RationalValue(BigInt.one, BigInt.one << 2000).toDouble, 0);
      expect(RationalValue(BigInt.one, BigInt.from(3)).toDouble, 1 / 3);
    });
  });

  group('RealValue', () {
    test('equality', () {
      expect(RealValue(0.5), RealValue(0.5));
      expect(RealValue(0.5), isNot(RealValue(0.6)));
    });
  });

  group('rational helpers', () {
    test('intSqrt', () {
      expect(Rational.intSqrt(BigInt.zero), BigInt.zero);
      expect(Rational.intSqrt(BigInt.from(16)), BigInt.from(4));
      expect(Rational.intSqrt(BigInt.from(17)), BigInt.from(4));
      expect(
        Rational.intSqrt(BigInt.from(10).pow(100)),
        BigInt.from(10).pow(50),
      );
    });

    test('exactKthRoot', () {
      expect(Rational.exactKthRoot(BigInt.from(8), 3), BigInt.two);
      expect(Rational.exactKthRoot(BigInt.from(9), 2), BigInt.from(3));
      expect(Rational.exactKthRoot(BigInt.from(10), 2), isNull);
      expect(Rational.exactKthRoot(-BigInt.from(8), 3), BigInt.from(-2));
      expect(Rational.exactKthRoot(-BigInt.from(4), 2), isNull);
      expect(Rational.exactKthRoot(BigInt.zero, 5), BigInt.zero);
      expect(Rational.exactKthRoot(BigInt.from(7), 1), BigInt.from(7));
    });

    test('floorDiv/ceilDiv', () {
      expect(Rational.floorDiv(BigInt.from(7), BigInt.two), BigInt.from(3));
      expect(Rational.floorDiv(BigInt.from(-7), BigInt.two), BigInt.from(-4));
      expect(Rational.floorDiv(BigInt.from(7), -BigInt.two), BigInt.from(-4));
      expect(Rational.ceilDiv(BigInt.from(7), BigInt.two), BigInt.from(4));
      expect(Rational.ceilDiv(BigInt.from(-7), BigInt.two), BigInt.from(-3));
    });

    test('hasOnlyPrimeFactors25', () {
      expect(Rational.hasOnlyPrimeFactors25(BigInt.from(8)), isTrue);
      expect(Rational.hasOnlyPrimeFactors25(BigInt.from(25)), isTrue);
      expect(Rational.hasOnlyPrimeFactors25(BigInt.from(40)), isTrue);
      expect(Rational.hasOnlyPrimeFactors25(BigInt.from(3)), isFalse);
      expect(Rational.hasOnlyPrimeFactors25(BigInt.from(6)), isFalse);
    });

    test('factorial/binomial/permutations', () {
      expect(Rational.factorial(0), BigInt.one);
      expect(Rational.factorial(5), BigInt.from(120));
      expect(Rational.binomial(5, 2), BigInt.from(10));
      expect(Rational.binomial(5, 5), BigInt.one);
      expect(Rational.permutations(5, 2), BigInt.from(20));
    });
  });

  group('quotientToDouble rounds once', () {
    BigInt two(int e) => BigInt.one << e;

    test('subnormal range (no double rounding)', () {
      // Just above half of the smallest subnormal: rounds up, not to 0.
      expect(
        RationalValue.quotientToDouble(two(1100) + BigInt.one, two(2175)),
        5e-324,
      );
      // Exactly half: ties to even, 0.
      expect(RationalValue.quotientToDouble(BigInt.one, two(1075)), 0);
      expect(RationalValue.quotientToDouble(BigInt.from(3), two(1075)), 1e-323);
      expect(RationalValue.quotientToDouble(BigInt.one, two(1074)), 5e-324);
      expect(RationalValue.quotientToDouble(BigInt.one, two(1200)), 0);
      // 1.5 · 2^-1074 · (1 + 2^-60): just above a tie.
      expect(
        RationalValue.quotientToDouble(
          BigInt.from(3) * (two(60) + BigInt.one),
          two(1135),
        ),
        1e-323,
      );
      expect(
        RationalValue.quotientToDouble(-(two(1100) + BigInt.one), two(2175)),
        -5e-324,
      );
    });

    test('normal range, ties and the overflow boundary', () {
      expect(RationalValue.quotientToDouble(BigInt.one, BigInt.from(3)), 1 / 3);
      expect(
        RationalValue.quotientToDouble(two(53) + BigInt.one, BigInt.one),
        9007199254740992.0,
      );
      expect(
        RationalValue.quotientToDouble(two(53) + BigInt.from(3), BigInt.one),
        9007199254740996.0,
      );
      expect(
        RationalValue.quotientToDouble(two(1024) - two(970), BigInt.one),
        double.infinity,
      );
      expect(
        RationalValue.quotientToDouble(
          two(1024) - two(970) - BigInt.one,
          BigInt.one,
        ),
        1.7976931348623157e308,
      );
      expect(
        RationalValue.quotientToDouble(BigInt.from(10).pow(400), BigInt.one),
        double.infinity,
      );
      expect(
        RationalValue.quotientToDouble(
          BigInt.from(123456789),
          BigInt.from(1000),
        ),
        123456.789,
      );
    });
  });

  group('RationalValue.parse accepts exactly what its doc says', () {
    test('valid literals', () {
      expect(RationalValue.parse('.5'), RationalValue.parse('0.5'));
      expect(RationalValue.parse('5.'), RationalValue.fromInt(5));
      expect(RationalValue.parse('−2,5'), RationalValue.parse('-2.5'));
      expect(RationalValue.parse('+3'), RationalValue.fromInt(3));
      expect(RationalValue.parse('1e+5'), RationalValue.fromInt(100000));
      expect(RationalValue.parse(' 7 '), RationalValue.fromInt(7));
      expect(RationalValue.parse('-0.000'), RationalValue.fromInt(0));
      expect(
        RationalValue.parse('1.5E-3'),
        RationalValue(BigInt.from(3), BigInt.from(2000)),
      );
    });

    test('invalid literals throw a FormatException', () {
      for (final text in [
        '',
        '.',
        '--1',
        '+-1',
        '0x10',
        '1 000',
        '1.2.3',
        '1,2.3',
        '1e',
        'e5',
        '1e5.5',
        '1e--5',
        'abc',
      ]) {
        expect(
          () => RationalValue.parse(text),
          throwsFormatException,
          reason: '"$text"',
        );
      }
    });

    test('a huge exponent is clamped instead of computed', () {
      final big = RationalValue.parse('1E999999999999999999999');
      expect(big.num.bitLength, lessThan(20000));
      expect(big.num.bitLength, greaterThan(ValueOps.maxBits));
      final tiny = RationalValue.parse('1E-999999999999999999999');
      expect(tiny.den.bitLength, greaterThan(ValueOps.maxBits));
      expect(tiny.den.bitLength, lessThan(20000));
    });
  });
}
