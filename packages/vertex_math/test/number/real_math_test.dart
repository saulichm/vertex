import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/src/number/real_math.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

void main() {
  void near(double actual, double expected, [double rel = 1e-14]) => expect(
    actual / expected,
    closeTo(1, rel),
    reason: '$actual vs $expected',
  );

  group('RealMath', () {
    test('small arguments keep all digits', () {
      near(RealMath.sinh(1e-10), 1e-10);
      near(RealMath.sinh(1e-5), 1.0000000000166667e-5);
      near(RealMath.sinh(1e-17), 1e-17);
      near(RealMath.tanh(1e-10), 1e-10);
      near(RealMath.tanh(1e-5), 9.999999999666667e-6);
      near(RealMath.asinh(1e-10), 1e-10);
      near(RealMath.asinh(-1e-17), -1e-17);
      near(RealMath.atanh(1e-10), 1e-10);
      near(RealMath.atanh(-1e-5), -1.0000000000333334e-5);
      near(RealMath.acosh1p(1e-10), 1.41421356236131e-5, 1e-13);
      near(RealMath.expm1(1e-10), 1.00000000005e-10);
      near(RealMath.log1p(1e-10), 9.9999999995e-11);
    });

    test('ordinary arguments', () {
      near(RealMath.sinh(1), 1.1752011936438014);
      near(RealMath.cosh(1), 1.5430806348152437);
      near(RealMath.tanh(1), 0.7615941559557649);
      near(RealMath.asinh(1), 0.881373587019543);
      near(RealMath.acosh(2), 1.3169578969248166);
      near(RealMath.atanh(0.5), 0.5493061443340549);
      near(RealMath.sinh(-3), -10.017874927409903);
      near(RealMath.sinh(30), 5343237290762.231);
      near(RealMath.cosh(30), 5343237290762.231);
      expect(RealMath.cosh(0), 1);
      expect(RealMath.sinh(0), 0);
    });

    test('large arguments neither overflow early nor lose the result', () {
      near(RealMath.sinh(710), 1.1169973830808557e308, 1e-12);
      near(RealMath.cosh(710), 1.1169973830808557e308, 1e-12);
      expect(RealMath.sinh(711), double.infinity);
      near(RealMath.asinh(1e200), 200 * math.ln10 + math.ln2);
      near(RealMath.asinh(-1e200), -(200 * math.ln10 + math.ln2));
      near(RealMath.acosh(1e200), 200 * math.ln10 + math.ln2);
      expect(RealMath.tanh(1000), 1);
      expect(RealMath.tanh(-1000), -1);
    });

    test('domains', () {
      expect(RealMath.acosh(0.5), isNaN);
      expect(RealMath.atanh(1), isNaN);
      expect(RealMath.atanh(-2), isNaN);
      expect(RealMath.tanh(double.nan), isNaN);
    });
  });

  group('hyperbolic functions in the evaluator', () {
    test('small arguments', () {
      expectDisplay('sinh(1e-10)', '≈ 1×10⁻¹⁰');
      expectDisplay('tanh(1e-10)', '≈ 1×10⁻¹⁰');
      expectDisplay('asinh(1e-10)', '≈ 1×10⁻¹⁰');
      expectDisplay('atanh(1e-10)', '≈ 1×10⁻¹⁰');
      expectDisplay('sinh(1e-5)', '≈ 0,0000100000000002');
      expectDisplay('acosh(1.0000000001)', '≈ 0,0000141421356236');
      expectDisplay('sinh(0)', '= 0');
      expectDisplay('cosh(0)', '= 1');
    });

    test('large and exact out-of-range arguments', () {
      expectDisplay('asinh(1e200)', '≈ 461,210165779');
      expectDisplay('acosh(1e200)', '≈ 461,210165779');
      expectDisplay('asinh(1e400)', '≈ 921,727184378');
      expectDisplay('acosh(1e400)', '≈ 921,727184378');
      expectDisplay('asinh(-1e400)', '≈ −921,727184378');
      expectMathError<DomainError>('acosh(1-1e-30)');
      expectMathError<DomainError>('atanh(1)');
      expectDisplay('atanh(1-1e-20)', '≈ 23,3724245202');
      expectMathError<OverflowError>('sinh(1000)');
    });

    test('compiled twins agree', () {
      double at(String linear, double x) {
        final tokens =
            (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
        final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
        return Compiler.compile(
          (stmt as ExprStatement).expr,
          Environment.empty,
          AngleMode.rad,
        )(x);
      }

      near(at('sinh(x)', 1e-10), 1e-10);
      near(at('tanh(x)', 1e-10), 1e-10);
      near(at('asinh(x)', 1e200), 200 * math.ln10 + math.ln2);
      near(at('acosh(x)', 1e200), 200 * math.ln10 + math.ln2);
      near(at('atanh(x)', 1e-10), 1e-10);
      expect(at('acosh(x)', 0.5), isNaN);
      expect(at('atanh(x)', 1), isNaN);
    });
  });
}
