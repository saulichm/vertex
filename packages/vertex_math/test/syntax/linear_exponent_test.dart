import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// The operand of a linear `^`/`√` is one (signed) operand: a following
/// factor is not pulled into the exponent or the radicand.
void main() {
  String sexpr(String linear) {
    final tokens =
        (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
    return toSExpr((Parser.parse(tokens) as Ok<Statement, MathError>).value);
  }

  String direct(MathRow row) {
    final tokens = (tokenizeRow(row) as Ok<List<Token>, MathError>).value;
    return toSExpr((Parser.parse(tokens) as Ok<Statement, MathError>).value)
        .replaceAll('(/ ', '(÷ ');
  }

  group('linear exponent', () {
    final cases = <String, String>{
      'e^(-x)sin(x)': '(*i (^ e (neg x)) (sin x))',
      '2^(3)x': '(*i (^ 2 3) x)',
      'x^(1/2)(x+1)': '(*i (^ x (÷ 1 2)) (+ x 1))',
      'x^2y': '(*i (^ x 2) y)',
      '3x^2y': '(*i (*i 3 (^ x 2)) y)',
      'x^-2y': '(*i (^ x (neg 2)) y)',
      'x^(2y)': '(^ x (*i 2 y))',
      '2^3^4': '(^ 2 (^ 3 4))',
      '2^-3^2': '(^ 2 (neg (^ 3 2)))',
      '2^--3': '(^ 2 (neg (neg 3)))',
      '2^3!': '(^ 2 (! 3))',
      '-2^2': '(neg (^ 2 2))',
      '2^1/2': '(÷ (^ 2 1) 2)',
      '√(4)x': '(*i (sqrt 4) x)',
      '√4x': '(*i (sqrt 4) x)',
      '√-4': '(sqrt (neg 4))',
      '2√3': '(*i 2 (sqrt 3))',
      '√2+3': '(+ (sqrt 2) 3)',
    };
    for (final entry in cases.entries) {
      test(entry.key, () => expect(sexpr(entry.key), entry.value));
    }

    test('an incomplete exponent stays incomplete', () {
      final tokens =
          (LinearLexer.tokenize('2^-') as Ok<List<Token>, MathError>).value;
      expect(
        (Parser.parse(tokens) as Err<Statement, MathError>).error,
        isA<IncompleteExpression>(),
      );
    });
  });

  group('toLinear keeps an implicit product in the exponent together', () {
    MathRow chars(String text) =>
        MathRow([for (final c in text.split('')) CharNode(c)]);
    final rows = <String, MathRow>{
      'x^(2y)': MathRow([const CharNode('x'), SupNode(exponent: chars('2y'))]),
      'x^(a(b))': MathRow([
        const CharNode('x'),
        SupNode(
          exponent: MathRow([
            const CharNode('a'),
            ParenNode(content: chars('b')),
          ]),
        ),
      ]),
      'x^-2': MathRow([const CharNode('x'), SupNode(exponent: chars('−2'))]),
      'x^(-2y)': MathRow([
        const CharNode('x'),
        SupNode(exponent: chars('−2y')),
      ]),
      'x^3!': MathRow([
        const CharNode('x'),
        const SupNode(
          exponent: MathRow([CharNode('3'), SymbolNode(SymbolKind.factorial)]),
        ),
      ]),
    };
    for (final entry in rows.entries) {
      test(entry.key, () {
        final text = (toLinear(entry.value) as Ok<String, MathError>).value;
        expect(text, entry.key);
        final back = (fromLinear(text) as Ok<MathRow, MathError>).value;
        expect(direct(back), direct(entry.value));
      });
    }
  });
}
