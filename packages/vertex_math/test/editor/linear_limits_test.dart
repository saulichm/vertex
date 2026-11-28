import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

/// Pasted text is untrusted: long flat input must fail cleanly instead
/// of overflowing the stack.
void main() {
  group('fromLinear limits', () {
    test('a long flat sum is rejected as too long, not as too deep', () {
      const tooLong = Err<MathRow, MathError>(InputTooLong());
      // Beyond the character limit.
      expect(fromLinear(List.filled(20000, '1').join('+')), tooLong);
      // Within it, but beyond the token limit.
      final terms = maxLinearTokens ~/ 2 + 1;
      final text = List.filled(terms, '1').join('+');
      expect(text.length, lessThan(LinearLexer.maxLength));
      expect(fromLinear(text), tooLong);
    });

    test('long implicit and postfix chains are rejected', () {
      expect(fromLinear('x' * 20000).isErr, isTrue);
      expect(fromLinear('x${'!' * 20000}').isErr, isTrue);
    });

    test('a single over-long number is rejected', () {
      // One token, so the token limit alone would let it through.
      expect(
        fromLinear('9' * (LinearLexer.maxLength + 1)),
        const Err<MathRow, MathError>(InputTooLong()),
      );
      final pasted = okValue(fromLinear('9' * 1500));
      expect(pasted.length, 1500);
    });

    test('a long chain of divisions is rejected as too deep', () {
      // a/b/c/… nests one fraction per division.
      String chain(int divisions) => '1${'/2' * divisions}';
      final row = okValue(fromLinear(chain(maxRowNesting)));
      expect(tokenizeRow(row).flatMap(Parser.parse).isOk, isTrue);
      expect(
        fromLinear(chain(maxRowNesting + 1)),
        const Err<MathRow, MathError>(RecursionTooDeep()),
      );
      expect(fromLinear(chain(900)).isErr, isTrue);
    });

    test('a sum below the token limit still pastes', () {
      final text = List.filled(900, '1').join('+');
      final row = (fromLinear(text) as Ok<MathRow, MathError>).value;
      expect(row.length, 1799);
    });
  });

  group('astToRow limits', () {
    final one = NumberLit(RationalValue.fromInt(1));

    test('flat chains of any length become one row', () {
      final sum = okValue(astToRow(sumChain(const VarRef('x'), 50000)));
      expect(sum.length, 100001);
      Expr tower = const VarRef('x');
      Expr signs = const VarRef('x');
      Expr product = const VarRef('x');
      Expr powers = const VarRef('x');
      for (var i = 0; i < 50000; i++) {
        tower = Postfix(PostfixOp.factorial, tower);
        signs = Unary(UnaryOp.neg, signs);
        product = Binary(BinaryOp.mul, product, const VarRef('y'));
        powers = Binary(BinaryOp.pow, powers, one);
      }
      expect(okValue(astToRow(tower)).length, 50001);
      expect(okValue(astToRow(signs)).length, 50001);
      expect(okValue(astToRow(product)).length, 100001);
      expect(okValue(astToRow(powers)).length, 50001);
    });

    test('nesting beyond the limit is an error, not a stack overflow', () {
      Expr nested(int depth) {
        Expr e = const VarRef('x');
        for (var i = 0; i < depth; i++) {
          e = Call(const BuiltinRef('sin'), [e]);
        }
        return e;
      }

      final row = okValue(astToRow(nested(maxRowNesting)));
      expect(tokenizeRow(row).flatMap(Parser.parse).isOk, isTrue);
      const tooDeep = Err<MathRow, MathError>(RecursionTooDeep());
      expect(astToRow(nested(maxRowNesting + 1)), tooDeep);
      expect(astToRow(nested(100000)), tooDeep);
      expect(statementToRow(VarDefinition('a', nested(100000))), tooDeep);
      // Right-nested sums need a parenthesis per level.
      Expr sums = one;
      for (var i = 0; i < 100000; i++) {
        sums = Binary(BinaryOp.add, one, sums);
      }
      expect(astToRow(sums), tooDeep);
    });
  });

  group('toLinear of incomplete rows', () {
    MathRow chars(String text) =>
        MathRow([for (final c in text.split('')) CharNode(c)]);

    bool parses(MathRow row) {
      final tokens = tokenizeRow(row);
      if (tokens is! Ok<List<Token>, MathError>) return false;
      return Parser.parse(tokens.value).isOk;
    }

    /// The text of [row] must not parse if the row itself does not.
    void expectStillAnError(MathRow row) {
      expect(parses(row), isFalse);
      final text = toLinear(row);
      if (text is Ok<String, MathError>) {
        expect(fromLinear(text.value).isErr, isTrue, reason: text.value);
      }
    }

    test('a slot that ends in an operator does not take what follows', () {
      for (final slot in ['+', '−', '−−', '2×', '3÷']) {
        // a/(slot) − 5: the fraction is incomplete.
        expectStillAnError(
          MathRow([
            FractionNode(numerator: chars('a'), denominator: chars(slot)),
            ...chars('−5').nodes,
          ]),
        );
        expectStillAnError(
          MathRow([
            FractionNode(numerator: chars(slot), denominator: chars('a')),
          ]),
        );
        expectStillAnError(
          MathRow([
            const CharNode('x'),
            SupNode(exponent: chars(slot)),
            const CharNode('y'),
          ]),
        );
      }
    });

    test('a number directly after a base literal stays an error', () {
      expectStillAnError(chars('0o4.'));
      expectStillAnError(chars('0x1.5'));
    });

    test('complete slots are unchanged', () {
      final row = MathRow([
        FractionNode(numerator: chars('−a'), denominator: chars('−2')),
      ]);
      expect(toLinear(row), const Ok<String, MathError>('-a/-2'));
    });
  });
}
