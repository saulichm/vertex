import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/src/number/ops.dart';
import 'package:vertex_math/src/number/rational.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

void main() {
  Value okOf(Result<Value, MathError> r) => (r as Ok<Value, MathError>).value;
  MathError errOf(Result<Value, MathError> r) =>
      (r as Err<Value, MathError>).error;

  group('basic arithmetic', () {
    test('stay rational', () {
      expect(okOf(ValueOps.add(rat('1/3'), rat('1/6'))), rat('1/2'));
      expect(okOf(ValueOps.sub(rat('1'), rat('1/3'))), rat('2/3'));
      expect(okOf(ValueOps.mul(rat('2/3'), rat('3/4'))), rat('1/2'));
      expect(okOf(ValueOps.div(rat('1'), rat('4'))), rat('1/4'));
    });

    test('division by zero', () {
      expect(errOf(ValueOps.div(rat('1'), rat('0'))), isA<DivisionByZero>());
      expect(
        errOf(ValueOps.div(rat('1'), RealValue(0))),
        isA<DivisionByZero>(),
      );
      expect(errOf(ValueOps.div(rat('0'), rat('0'))), isA<DivisionByZero>());
    });

    test('0 times huge stays 0', () {
      final huge = RationalValue(BigInt.from(10).pow(1000), BigInt.one);
      expect(okOf(ValueOps.mul(rat('0'), huge)), rat('0'));
    });

    test('bit limit with a finite value falls back to double', () {
      // P/Q ≈ 1 with ~6000 bits each, coprime → real.
      final a = RationalValue(
        (BigInt.one << 3000) + BigInt.one,
        (BigInt.one << 3000) + BigInt.from(3),
      );
      final b = RationalValue(
        (BigInt.one << 3000) + BigInt.from(5),
        (BigInt.one << 3000) + BigInt.from(7),
      );
      final r = okOf(ValueOps.mul(a, b));
      expect(r, isA<RealValue>());
      expect((r as RealValue).v, closeTo(1, 1e-9));
    });

    test('bit limit with overflow → OverflowError', () {
      final huge = RationalValue(BigInt.from(10).pow(1000), BigInt.one);
      expect(errOf(ValueOps.mul(huge, huge)), isA<OverflowError>());
    });

    test('overflow beyond 1e308', () {
      final r = ValueOps.mul(RealValue(1e308), RealValue(10));
      expect(errOf(r), isA<OverflowError>());
    });
  });

  group('power', () {
    test('integer exact', () {
      expect(okOf(ValueOps.pow(rat('2'), rat('10'))), rat('1024'));
      expect(okOf(ValueOps.pow(rat('2'), rat('-2'))), rat('1/4'));
      expect(okOf(ValueOps.pow(rat('-2'), rat('3'))), rat('-8'));
      expect(okOf(ValueOps.pow(rat('3/2'), rat('2'))), rat('9/4'));
    });

    test('zero cases', () {
      expect(okOf(ValueOps.pow(rat('0'), rat('0'))), rat('1'));
      expect(okOf(ValueOps.pow(rat('0'), rat('5'))), rat('0'));
      expect(errOf(ValueOps.pow(rat('0'), rat('-1'))), isA<DivisionByZero>());
    });

    test('rational exponents exact where possible', () {
      expect(okOf(ValueOps.pow(rat('9/4'), rat('1/2'))), rat('3/2'));
      expect(okOf(ValueOps.pow(rat('8'), rat('1/3'))), rat('2'));
      expect(okOf(ValueOps.pow(rat('-8'), rat('1/3'))), rat('-2'));
      expect(okOf(ValueOps.pow(rat('4'), rat('3/2'))), rat('8'));
    });

    test('non-exact roots → real or domain', () {
      final r = okOf(ValueOps.pow(rat('2'), rat('1/2')));
      expect(r, isA<RealValue>());
      expect((r as RealValue).v, closeTo(1.4142135623730951, 1e-15));
      expect(errOf(ValueOps.pow(rat('-4'), rat('1/2'))), isA<DomainError>());
    });

    test('large exponents → double', () {
      final r = okOf(ValueOps.pow(rat('1001/1000'), rat('2000')));
      expect(r, isA<RealValue>());
      expect((r as RealValue).v, closeTo(7.3817, 0.001));
      // 2^2000 fits the bit limit and is exact.
      expect(
        okOf(ValueOps.pow(rat('2'), rat('2000'))),
        RationalValue(BigInt.two.pow(2000), BigInt.one),
      );
      expect(errOf(ValueOps.pow(rat('2'), rat('5000'))), isA<OverflowError>());
    });

    test('a base near 1 with a large exponent keeps its digits', () {
      double powOf(String base, String exponent) =>
          okOf(ValueOps.pow(rat(base), rat(exponent))).toDouble;
      // (1 + 1/n)^n = exp(n·ln(1 + 1/n)) = exp(1 − 1/(2n) + 1/(3n²) − …).
      double limit(double n) => math.exp(1 - 1 / (2 * n) + 1 / (3 * n * n));
      for (final (base, exponent, n) in [
        ('1.000001', '1000000', 1e6),
        ('1.00000001', '100000000', 1e8),
        ('1.0000000001', '10000000000', 1e10),
        ('1.000000000000001', '1000000000000000', 1e15),
      ]) {
        final expected = limit(n);
        expect(
          powOf(base, exponent),
          closeTo(expected, 4e-15 * expected),
          reason: '$base^$exponent',
        );
      }
      // The base 1 + 1e-16 is the double 1, the power is still e.
      expect(
        powOf('1.0000000000000001', '10000000000000000'),
        closeTo(math.e, 1e-14),
      );
      // Below 1, with a negative and with a fractional exponent.
      expect(
        powOf('0.999999', '1000000'),
        closeTo(math.exp(-1 - 5e-7 - 1 / 3e12), 1e-15),
      );
      expect(powOf('1.00000001', '-100000000'), closeTo(1 / limit(1e8), 1e-15));
      expect(
        powOf('1.00000001', '200000000.5'),
        closeTo(limit(1e8) * limit(1e8) * math.sqrt(1.00000001), 1e-13),
      );
      // A negative base keeps its sign by the parity of the exponent.
      expect(
        powOf('-1.000001', '1000001'),
        closeTo(-limit(1e6) * 1.000001, 1e-14),
      );
      expect(powOf('-1.000001', '1000000'), closeTo(limit(1e6), 1e-14));
    });

    test('small exponents and bases away from 1 use math.pow', () {
      double powOf(String base, String exponent) =>
          okOf(ValueOps.pow(rat(base), rat(exponent))).toDouble;
      expect(powOf('1.5', '1/3'), math.pow(1.5, 1 / 3));
      expect(powOf('1.1', '15.5'), math.pow(1.1, 15.5));
      expect(powOf('7', '100.5'), math.pow(7, 100.5));
      expect(ValueOps.powerUsesLog(rat('1.1'), 15.5), isFalse);
      expect(ValueOps.powerUsesLog(rat('1.1'), 16), isTrue);
      expect(ValueOps.powerUsesLog(rat('2'), 1e9), isFalse);
      expect(ValueOps.powerUsesLog(rat('1'), 1e9), isFalse);
      expect(ValueOps.powerUsesLog(rat('1e400'), 0.5), isTrue);
    });

    test('an exact base below the double range does not divide by zero', () {
      expect(
        errOf(ValueOps.pow(rat('1e-400'), rat('-5'))),
        isA<OverflowError>(),
      );
      expect(okOf(ValueOps.pow(rat('1e-400'), rat('5'))), RealValue(0));
      expect(okOf(ValueOps.pow(rat('1e400'), rat('-4'))), RealValue(0));
    });

    test('double path', () {
      expect(
        errOf(ValueOps.pow(RealValue(0), RealValue(-2))),
        isA<DivisionByZero>(),
      );
      expect(
        errOf(ValueOps.pow(RealValue(-2), RealValue(0.5))),
        isA<DomainError>(),
      );
      expect(
        errOf(ValueOps.pow(RealValue(10), RealValue(1000))),
        isA<OverflowError>(),
      );
    });

    test('base ±1 stays exact even for large exponents', () {
      expect(okOf(ValueOps.pow(rat('1'), rat('2000'))), rat('1'));
      expect(okOf(ValueOps.pow(rat('-1'), rat('2001'))), rat('-1'));
      expect(okOf(ValueOps.pow(rat('-1'), rat('2000'))), rat('1'));
      expect(okOf(ValueOps.pow(rat('1'), rat('1/3'))), rat('1'));
    });

    test('powers that are too large are not computed exactly', () {
      final r = okOf(ValueOps.pow(rat('1001/1000'), rat('500')));
      expect(r, isA<RealValue>());
      expect((r as RealValue).v, closeTo(1.64830, 0.0001));
      final big = RationalValue(BigInt.one << 4000, BigInt.one);
      expect(errOf(ValueOps.pow(big, rat('1000'))), isA<OverflowError>());
      // Still exact below the bound.
      expect(okOf(ValueOps.pow(rat('3'), rat('1000'))), isA<RationalValue>());
    });

    test('odd roots of negative non-powers', () {
      final a = okOf(ValueOps.pow(rat('-9'), rat('1/3'))) as RealValue;
      expect(a.v, closeTo(-2.080083823051904, 1e-15));
      final b = okOf(ValueOps.pow(rat('-9'), rat('2/3'))) as RealValue;
      expect(b.v, closeTo(4.326748710922225, 1e-14));
      final c = okOf(ValueOps.pow(RealValue(-9), rat('1/3'))) as RealValue;
      expect(c.v, closeTo(-2.080083823051904, 1e-15));
      expect(errOf(ValueOps.pow(rat('-9'), rat('1/2'))), isA<DomainError>());
    });
  });

  group('factorial & combinatorics', () {
    test('exact up to 1000', () {
      expect(okOf(ValueOps.factorial(rat('0'))), rat('1'));
      expect(okOf(ValueOps.factorial(rat('5'))), rat('120'));
      final f1000 = okOf(ValueOps.factorial(rat('1000')));
      expect(f1000, isA<RationalValue>());
      expect((f1000 as RationalValue).num.bitLength, greaterThan(4096));
    });

    test('error cases', () {
      expect(errOf(ValueOps.factorial(rat('3.5'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.factorial(rat('-1'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.factorial(rat('1001'))), isA<OverflowError>());
    });

    test('nCr/nPr', () {
      expect(okOf(ValueOps.nCr(rat('5'), rat('2'))), rat('10'));
      expect(okOf(ValueOps.nPr(rat('5'), rat('2'))), rat('20'));
      expect(errOf(ValueOps.nCr(rat('2'), rat('5'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.nCr(rat('2.5'), rat('1'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.nPr(rat('-1'), rat('0'))), isA<InvalidArgument>());
    });

    test('huge nCr/nPr overflow immediately', () {
      expect(
        errOf(ValueOps.nCr(rat('1000000'), rat('100000'))),
        isA<OverflowError>(),
      );
      expect(
        errOf(ValueOps.nPr(rat('1000000'), rat('90000'))),
        isA<OverflowError>(),
      );
      // Just below the bit limit the result stays exact.
      expect(okOf(ValueOps.nCr(rat('4000'), rat('600'))), isA<RationalValue>());
    }, timeout: const Timeout(Duration(seconds: 5)));
  });

  group('rounding & co', () {
    test('floor/ceil/round exact', () {
      expect(ValueOps.floorOf(rat('-7/2')), rat('-4'));
      expect(ValueOps.ceilOf(rat('7/2')), rat('4'));
      expect(ValueOps.roundOf(rat('5/2')), rat('3'));
      expect(ValueOps.roundOf(rat('-5/2')), rat('-3'));
      expect(ValueOps.absOf(rat('-3/2')), rat('3/2'));
    });

    test('mod Euclidean', () {
      expect(okOf(ValueOps.mod(rat('7'), rat('3'))), rat('1'));
      expect(okOf(ValueOps.mod(rat('-7'), rat('3'))), rat('2'));
      expect(okOf(ValueOps.mod(rat('7'), rat('-3'))), rat('-2'));
      expect(okOf(ValueOps.mod(rat('7.5'), rat('2'))), rat('3/2'));
      expect(errOf(ValueOps.mod(rat('1'), rat('0'))), isA<DivisionByZero>());
    });

    test('mod approximate with the sign of the divisor (like exact)', () {
      expect(okOf(ValueOps.mod(RealValue(7.5), rat('-2'))), RealValue(-0.5));
      expect(okOf(ValueOps.mod(RealValue(-7.5), rat('2'))), RealValue(0.5));
      expect(okOf(ValueOps.mod(RealValue(6), rat('-3'))), RealValue(0));
    });

    test('round approximate without the +0.5 error', () {
      expect(ValueOps.roundOf(RealValue(0.49999999999999994)), RealValue(0));
      expect(ValueOps.roundOf(RealValue(2.5)), RealValue(3));
      expect(ValueOps.roundOf(RealValue(-2.5)), RealValue(-3));
    });

    test('gcd/lcm integers', () {
      expect(okOf(ValueOps.gcd(rat('12'), rat('18'))), rat('6'));
      expect(okOf(ValueOps.lcm(rat('4'), rat('6'))), rat('12'));
      expect(okOf(ValueOps.gcd(rat('0'), rat('0'))), rat('0'));
      expect(errOf(ValueOps.gcd(rat('1.5'), rat('2'))), isA<InvalidArgument>());
    });

    test('gcd/lcm beyond 2^30', () {
      final p31 = RationalValue(BigInt.one << 31, BigInt.one);
      expect(okOf(ValueOps.gcd(p31, rat('4'))), rat('4'));
      expect(okOf(ValueOps.lcm(p31, rat('3'))), rat('6442450944'));
      expect(
        okOf(ValueOps.gcd(rat('1e30'), rat('1e20'))),
        rat('100000000000000000000'),
      );
      expect(okOf(ValueOps.gcd(RealValue(4294967296), rat('6'))), rat('2'));
    });

    test('min/max, exact on a tie', () {
      expect(ValueOps.minOf(rat('1/3'), RealValue(0.5)), rat('1/3'));
      expect(ValueOps.maxOf(rat('1/3'), RealValue(0.5)), RealValue(0.5));
      expect(ValueOps.minOf(RealValue(1), rat('1')), rat('1'));
      // A tie is exact in both orders.
      expect(ValueOps.maxOf(rat('1/2'), RealValue(0.5)), rat('1/2'));
      expect(ValueOps.maxOf(RealValue(0.5), rat('1/2')), rat('1/2'));
      expect(ValueOps.minOf(rat('1/2'), RealValue(0.5)), rat('1/2'));
      expect(ValueOps.minOf(RealValue(0.5), rat('1/2')), rat('1/2'));
    });

    test('percent', () {
      expect(okOf(ValueOps.percent(rat('10'))), rat('1/10'));
    });

    test('percent respects the bit limit', () {
      // 100^600 has 3987 bits, 100^700 has 4651.
      final small = RationalValue(BigInt.one, BigInt.from(100).pow(600));
      final exact = okOf(ValueOps.percent(small));
      expect(exact, RationalValue(BigInt.one, BigInt.from(100).pow(601)));
      final tiny = RationalValue(BigInt.one, BigInt.from(100).pow(700));
      expect(okOf(ValueOps.percent(tiny)), RealValue(0));
      // A value beyond both the bit limit and the double range.
      final huge = RationalValue(BigInt.from(10).pow(1300), BigInt.one);
      expect(errOf(ValueOps.percent(huge)), isA<OverflowError>());
    });
  });

  group('robustToDouble', () {
    test('full precision for a huge numerator and denominator', () {
      final v = RationalValue(BigInt.parse('1' * 400), BigInt.parse('3' * 399));
      expect(ValueOps.robustToDouble(v), 10 / 3);
      expect(
        ValueOps.robustToDouble(ValueOps.negate(v) as RationalValue),
        -10 / 3,
      );
    });
  });

  group('asInt', () {
    test('limits', () {
      expect(ValueOps.asInt(rat('5')), 5);
      expect(ValueOps.asInt(rat('5/2')), isNull);
      expect(ValueOps.asInt(RealValue(5)), 5);
      expect(ValueOps.asInt(RealValue(5.5)), isNull);
      expect(
        ValueOps.asInt(RationalValue(BigInt.from(10).pow(30), BigInt.one)),
        isNull,
      );
    });

    test('integer powers stay exact while the result fits the bit limit', () {
      Value pow(RationalValue b, int n) => (ValueOps.pow(
        b,
        RationalValue.fromInt(n),
      ) as Ok<Value, MathError>).value;
      final third = RationalValue(BigInt.one, BigInt.from(3));
      expect(
        pow(third, 1025),
        RationalValue(BigInt.one, BigInt.from(3).pow(1025)),
      );
      expect(
        pow(RationalValue.fromInt(2), -2000),
        RationalValue(BigInt.one, BigInt.two.pow(2000)),
      );
      expect(
        pow(RationalValue.fromInt(10), 1200),
        RationalValue(BigInt.from(10).pow(1200), BigInt.one),
      );
      expect(
        pow(RationalValue.fromInt(7), 1400),
        RationalValue(BigInt.from(7).pow(1400), BigInt.one),
      );
      // Beyond the limit: double, and here overflow.
      expect(
        ValueOps.pow(RationalValue.fromInt(2), RationalValue.fromInt(5000)),
        isA<Err<Value, MathError>>(),
      );
      expect(
        ValueOps.pow(
          RationalValue.fromInt(2),
          RationalValue(BigInt.from(10).pow(30), BigInt.one),
        ),
        isA<Err<Value, MathError>>(),
      );
    });

    test('roots and powers of exact values outside the double range', () {
      final big = RationalValue(BigInt.from(10).pow(401), BigInt.one);
      final tiny = RationalValue(BigInt.one, BigInt.from(10).pow(401));
      RationalValue q(int n, int d) =>
          RationalValue(BigInt.from(n), BigInt.from(d));
      double pow(Value b, Value e) =>
          (ValueOps.pow(b, e) as Ok<Value, MathError>).value.toDouble;
      void near(double actual, double expected) =>
          expect(actual / expected, closeTo(1, 1e-11));
      near(pow(big, q(1, 2)), 3.1622776601683795e200);
      near(pow(tiny, q(1, 2)), 3.1622776601683794e-201);
      near(pow(tiny, q(1, 3)), 2.154434690031884e-134);
      near(pow(big, q(-1, 3)), 2.154434690031884e-134);
      near(pow(ValueOps.negate(big), q(1, 3)), -4.641588833612779e133);
      near(pow(ValueOps.negate(big), q(2, 3)), 2.1544346900318843e267);
      near(pow(big, RealValue(0.25)), 1.7782794100389228e100);
      expect(
        ValueOps.pow(ValueOps.negate(big), q(1, 2)),
        isA<Err<Value, MathError>>(),
      );
      expect(ValueOps.pow(big, q(3, 2)), isA<Err<Value, MathError>>());
    });

    test('huge integers are too large, not "not an integer"', () {
      final big = RationalValue(BigInt.from(10).pow(12), BigInt.one);
      final two = RationalValue.fromInt(2);
      MathError errOfR(Result<Value, MathError> r) =>
          (r as Err<Value, MathError>).error;
      Value okOfR(Result<Value, MathError> r) =>
          (r as Ok<Value, MathError>).value;
      expect(errOfR(ValueOps.factorial(big)), isA<OverflowError>());
      expect(
        okOfR(ValueOps.nCr(big, two)),
        RationalValue(
          BigInt.from(10).pow(12) *
              (BigInt.from(10).pow(12) - BigInt.one) ~/
              BigInt.two,
          BigInt.one,
        ),
      );
      expect(
        okOfR(
          ValueOps.nCr(big, RationalValue(big.num - BigInt.two, BigInt.one)),
        ),
        okOfR(ValueOps.nCr(big, two)),
      );
      expect(
        okOfR(ValueOps.nPr(big, two)),
        RationalValue(
          BigInt.from(10).pow(12) * (BigInt.from(10).pow(12) - BigInt.one),
          BigInt.one,
        ),
      );
      expect(okOfR(ValueOps.nCr(big, big)), RationalValue.fromInt(1));
      expect(
        errOfR(ValueOps.nPr(big, RationalValue.fromInt(200000))),
        isA<OverflowError>(),
      );
      expect(
        errOfR(ValueOps.nCr(RationalValue(BigInt.one, BigInt.two), two)),
        isA<InvalidArgument>(),
      );
      expect(
        okOfR(ValueOps.nCr(RationalValue.fromInt(5), two)),
        RationalValue.fromInt(10),
      );
      expect(
        okOfR(ValueOps.nPr(RationalValue.fromInt(5), two)),
        RationalValue.fromInt(20),
      );
    });

    test('an approximate zero does not make a product or quotient exact', () {
      final five = RationalValue.fromInt(5);
      Value okOfR(Result<Value, MathError> r) =>
          (r as Ok<Value, MathError>).value;
      expect(okOfR(ValueOps.mul(RealValue(0), five)), RealValue(0));
      expect(okOfR(ValueOps.mul(five, RealValue(0))), RealValue(0));
      expect(okOfR(ValueOps.div(RealValue(0), five)), RealValue(0));
      // Also next to an exact value beyond the double range (0 · ∞).
      final huge = RationalValue(BigInt.from(10).pow(400), BigInt.one);
      expect(okOfR(ValueOps.mul(RealValue(0), huge)), RealValue(0));
      expect(
        okOfR(ValueOps.mul(RationalValue.fromInt(0), RealValue(3.5))),
        RationalValue.fromInt(0),
      );
      expect(
        okOfR(ValueOps.div(RationalValue.fromInt(0), RealValue(3.5))),
        RationalValue.fromInt(0),
      );
    });
  });

  group('approximate operands and error branches', () {
    test('double add/sub, negate, percent', () {
      Value okOf(Result<Value, MathError> r) =>
          (r as Ok<Value, MathError>).value;
      expect(okOf(ValueOps.add(RealValue(0.1), rat('0.2'))), isA<RealValue>());
      expect(okOf(ValueOps.sub(RealValue(0.3), rat('0.1'))), isA<RealValue>());
      expect(ValueOps.negate(RealValue(2)), RealValue(-2));
      expect(okOf(ValueOps.percent(RealValue(10))), RealValue(0.1));
    });

    test('real floor/ceil/round', () {
      expect(ValueOps.floorOf(RealValue(2.9)), RealValue(2));
      expect(ValueOps.ceilOf(RealValue(2.1)), RealValue(3));
      expect(ValueOps.roundOf(RealValue(2.5)), RealValue(3));
      expect(ValueOps.roundOf(RealValue(-2.5)), RealValue(-3));
    });

    test('real mod', () {
      final r = ValueOps.mod(RealValue(7.5), rat('2'));
      expect((r as Ok<Value, MathError>).value, RealValue(1.5));
    });

    test('error branches', () {
      MathError errOf(Result<Value, MathError> r) =>
          (r as Err<Value, MathError>).error;
      expect(errOf(ValueOps.lcm(rat('1.5'), rat('2'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.nCr(rat('-1'), rat('0'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.nPr(rat('2.5'), rat('1'))), isA<InvalidArgument>());
      expect(errOf(ValueOps.nPr(rat('2'), rat('5'))), isA<InvalidArgument>());
    });

    test('reciprocal rational exponents', () {
      Value okOf(Result<Value, MathError> r) =>
          (r as Ok<Value, MathError>).value;
      MathError errOf(Result<Value, MathError> r) =>
          (r as Err<Value, MathError>).error;
      expect(okOf(ValueOps.pow(rat('4'), rat('-1/2'))), rat('1/2'));
      expect(errOf(ValueOps.pow(rat('-2'), rat('-1/2'))), isA<DomainError>());
    });

    test('huge rational exponents → double', () {
      MathError errOf(Result<Value, MathError> r) =>
          (r as Err<Value, MathError>).error;
      final huge = RationalValue(
        BigInt.from(10).pow(100) + BigInt.one,
        BigInt.from(3),
      );
      expect(errOf(ValueOps.pow(rat('2'), huge)), isA<OverflowError>());
    });

    test('robust double conversion', () {
      expect(
        ValueOps.robustToDouble(RationalValue(BigInt.from(3), BigInt.two)),
        1.5,
      );
      expect(
        ValueOps.robustToDouble(
          RationalValue(-BigInt.from(10).pow(5000), BigInt.one),
        ),
        double.negativeInfinity,
      );
      expect(
        ValueOps.robustToDouble(
          RationalValue(BigInt.one, BigInt.from(10).pow(5000)),
        ),
        0,
      );
    });

    test('rational error branches', () {
      expect(() => Rational.intSqrt(BigInt.from(-1)), throwsArgumentError);
      expect(() => Rational.exactKthRoot(BigInt.two, 0), throwsArgumentError);
      expect(
        () => Rational.floorDiv(BigInt.one, BigInt.zero),
        throwsArgumentError,
      );
      expect(
        () => Rational.ceilDiv(BigInt.one, BigInt.zero),
        throwsArgumentError,
      );
      expect(() => Rational.pow10(-1), throwsArgumentError);
      expect(() => Rational.factorial(-1), throwsArgumentError);
      expect(() => Rational.binomial(2, 5), throwsArgumentError);
      expect(() => Rational.permutations(2, 5), throwsArgumentError);
      expect(Rational.ceilDiv(BigInt.from(7), -BigInt.two), BigInt.from(-3));
    });

    test('exact 1000th root of 2^1000', () {
      expect(Rational.exactKthRoot(BigInt.two.pow(1000), 1000), BigInt.two);
    });

    test('1001! overflows', () {
      expect(
        ValueOps.factorial(RationalValue.fromInt(1001)),
        isA<Err<Value, MathError>>(),
      );
    });
  });
}
