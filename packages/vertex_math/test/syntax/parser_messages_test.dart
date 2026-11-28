import 'package:test/test.dart';
import 'package:vertex_math/src/syntax/tokens.dart';
import 'package:vertex_math/vertex_math.dart';

/// The `found` text of [UnexpectedToken] is shown to the user, so it
/// must be English.
void main() {
  MathError errorOf(String linear) {
    final tokens =
        (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
    return (Parser.parse(tokens) as Err<Statement, MathError>).error;
  }

  test('a function name without parentheses reports the end', () {
    expect(errorOf('sin'), const UnexpectedToken(found: 'end'));
  });

  test('a structure token after a function name is named in English', () {
    final tokens = <Token>[
      const NameTok('sin'),
      FractionTok(
        SlotStream(const [NameTok('x')]),
        SlotStream(const [NameTok('y')]),
      ),
    ];
    final error = (Parser.parse(tokens) as Err<Statement, MathError>).error;
    expect(error, const UnexpectedToken(found: 'fraction'));
  });
}
