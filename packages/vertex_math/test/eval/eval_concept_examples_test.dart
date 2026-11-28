import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

/// Appendix B.1: evaluation (DEG, format Auto). Binding reference cases.
void main() {
  group('B.1 evaluation', () {
    final cases = <String, String>{
      '0.1+0.2': '= 0,3',
      '1/3+1/6': '= 0,5',
      '1/3': '≈ 0,333333333333',
      '2^10': '= 1024',
      // 10 digits per rule 10.5.5 (the B.1 example has 11).
      '2^100': '≈ 1,2676506×10³⁰',
      '-2^2': '= −4',
      '(-2)^2': '= 4',
      'sin(30)': '= 0,5',
      'cos(90)': '= 0',
      'sin(45)': '≈ 0,707106781187',
      'asin(0.5)': '= 30',
      'sqrt(9/4)': '= 1,5',
      'sqrt(2)': '≈ 1,41421356237',
      '8^(1/3)': '= 2',
      '20!': '≈ 2,432902008×10¹⁸',
      '200+10%': '= 220',
      '50*10%': '= 5',
      '10^400': '= 1×10⁴⁰⁰',
      '1E-7': '= 1×10⁻⁷',
      '123456789012': '= 123 456 789 012',
      'nCr(5,2)': '= 10',
      '2pi': '≈ 6,28318530718',
    };
    for (final entry in cases.entries) {
      test(entry.key, () => expectDisplay(entry.key, entry.value));
    }

    test('1÷2x with a free x is a function of x', () {
      final tokens =
          (LinearLexer.tokenize('1÷2x') as Ok<List<Token>, MathError>).value;
      final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
      final resolved = (Resolver.resolve(
        stmt,
        Environment.empty,
      ) as Ok<ResolvedStatement, MathError>).value;
      expect(resolved.isFunctionOfX, isTrue);
      expect(toSExpr(stmt), '(÷ 1 (*i 2 x))');
    });

    test('1/3 as a fraction by tap', () {
      final r = evaluateLinear('1/3');
      final formatted = (r as Ok<FormattedNumber, MathError>).value;
      expect(formatted.isExact, isFalse);
      final asFraction = Formatter.format(
        RationalValue(BigInt.one, BigInt.from(3)),
        const FormatSettings(separator: ','),
        override: DisplayOverride.fraction,
      );
      expect(asFraction.toDisplayString(separator: ','), '= 1/3');
      expect(asFraction.isExact, isTrue);
    });

    group('errors', () {
      test('tan(90) not defined', () {
        final r = evaluateLinear('tan(90)');
        expect(r, isA<Err<FormattedNumber, MathError>>());
        final err = (r as Err<FormattedNumber, MathError>).error;
        expect(err, isA<UndefinedError>());
        expect((err as UndefinedError).fn, 'tan');
        expect(err.arg, '90°');
      });
      test('3.5! integers only', () {
        final r = evaluateLinear('3.5!');
        final err = (r as Err<FormattedNumber, MathError>).error;
        expect(err, isA<InvalidArgument>());
        expect((err as InvalidArgument).fn, '!');
      });
      test(
        '1/0 division by zero',
        () => expectMathError<DivisionByZero>('1/0'),
      );
      test('ln(0) domain', () {
        final r = evaluateLinear('ln(0)');
        final err = (r as Err<FormattedNumber, MathError>).error;
        expect(err, isA<DomainError>());
        expect((err as DomainError).fn, 'ln');
      });
      test(
        'e^1000 number too large',
        () => expectMathError<OverflowError>('e^1000'),
      );
    });
  });
}
