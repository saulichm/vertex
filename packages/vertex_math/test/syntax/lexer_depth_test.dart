import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// Hostile nesting is rejected up front instead of recursing.
void main() {
  test('deeply nested parentheses are rejected without throwing', () {
    for (final n in [Parser.maxDepth + 1, 2000, 9999]) {
      final text = '${'(' * n}1${')' * n}';
      expect(
        LinearLexer.tokenize(text),
        const Err<List<Token>, MathError>(RecursionTooDeep()),
        reason: '$n levels',
      );
    }
  });

  test('deeply nested function calls are rejected', () {
    final text = '${'sqrt(' * 3000}1${')' * 3000}';
    expect(fromLinear(text), const Err<MathRow, MathError>(RecursionTooDeep()));
  });

  test('nesting beyond the length limit is rejected as too long', () {
    for (final n in [20000, 200000]) {
      expect(
        LinearLexer.tokenize('${'(' * n}1${')' * n}'),
        const Err<List<Token>, MathError>(InputTooLong()),
        reason: '$n levels',
      );
    }
  });

  test('nesting up to the parser limit still tokenizes', () {
    const n = Parser.maxDepth;
    expect(LinearLexer.tokenize('${'(' * n}1${')' * n}').isOk, isTrue);
  });

  test('many sibling groups are not counted as nesting', () {
    final text = List.filled(300, '(1)').join('+');
    expect(LinearLexer.tokenize(text).isOk, isTrue);
  });
}
