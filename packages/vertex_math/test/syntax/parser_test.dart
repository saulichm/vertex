import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Appendix B.3: parser/precedence as S-expressions.
void main() {
  String sexpr(String linear, {Set<String> userFunctions = const {}}) {
    final tokens =
        (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
    final stmt = (Parser.parse(
      tokens,
      userFunctions: userFunctions,
    ) as Ok<Statement, MathError>).value;
    return toSExpr(stmt);
  }

  group('B.3 parser/precedence', () {
    final cases = <String, String>{
      '1+2*3': '(+ 1 (* 2 3))',
      '2x^2': '(*i 2 (^ x 2))',
      '-x^2': '(neg (^ x 2))',
      // Normalized: '/' and '÷' are the same operator.
      '1/2x': '(÷ 1 (*i 2 x))',
      '1÷2x': '(÷ 1 (*i 2 x))',
      '3!^2': '(^ (! 3) 2)',
      'sin(x)^2': '(^ (sin x) 2)',
      '200+10%': '(percentOf + 200 10)',
      'f(x):=x^2': '(defun f x (^ x 2))',
    };
    for (final entry in cases.entries) {
      test(entry.key, () => expect(sexpr(entry.key), entry.value));
    }

    test('/ and ÷ produce identical ASTs', () {
      expect(sexpr('1/2x'), sexpr('1÷2x'));
    });

    test('-2x binds implicit before unary', () {
      expect(sexpr('-2x'), '(neg (*i 2 x))');
    });

    test('2^3^2 right-associative (linear)', () {
      expect(sexpr('2^3^2'), '(^ 2 (^ 3 2))');
    });

    test('2^-1 with a unary exponent', () {
      expect(sexpr('2^-1'), '(^ 2 (neg 1))');
    });

    test('a parenthesized percentage is a number, not a percent operand', () {
      expect(sexpr('200+(10%)'), '(+ 200 (% 10))');
      expect(sexpr('200-(10%)'), '(- 200 (% 10))');
      expect(sexpr('200+((10%))'), '(+ 200 (% 10))');
      // The percent sign outside the parentheses still applies to 200.
      expect(sexpr('200+(10)%'), '(percentOf + 200 10)');
      expect(sexpr('200+(3+7)%'), '(percentOf + 200 (+ 3 7))');
      // An earlier group does not change a later operand.
      expect(sexpr('(5%)+200+10%'), '(percentOf + (+ (% 5) 200) 10)');
    });

    test('a := 3 as a definition', () {
      expect(sexpr('a := 3'), '(def a 3)');
    });

    test('f(2) without a definition is multiplication', () {
      expect(sexpr('f(2)'), '(*i f 2)');
    });

    test('f(2) with a definition is a call', () {
      expect(sexpr('f(2)', userFunctions: {'f'}), '(user:f 2)');
    });
  });
}
