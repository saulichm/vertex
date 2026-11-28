import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

/// Pasted E notation keeps mantissa and power of ten instead of being
/// expanded into (possibly thousands of) digits.
void main() {
  EditorState at(MathRow row) =>
      EditorState(root: row, cursor: Cursor(EditorPath(), row.length));

  String pasted(String text) =>
      debugString(at((fromLinear(text) as Ok<MathRow, MathError>).value));

  String direct(MathRow row) {
    final tokens = (tokenizeRow(row) as Ok<List<Token>, MathError>).value;
    return toSExpr((Parser.parse(tokens) as Ok<Statement, MathError>).value);
  }

  test('E notation becomes a number with ×10ⁿ', () {
    expect(pasted('6.022e23'), '6.022×10^{23}|');
    expect(pasted('1.6E-19'), '1.6×10^{−19}|');
    expect(pasted('1e3'), '1×10^{3}|');
    expect(pasted('2x+1,5e+2'), '2x+1.5×10^{2}|');
  });

  test('plain numbers stay digits', () {
    expect(pasted('1000'), '1000|');
    expect(pasted('0.00001'), '0.00001|');
  });

  test('huge exponents do not expand', () {
    for (final text in ['1e5000', '1e999999', '1e-999999', '1e99999999999']) {
      final row = (fromLinear(text) as Ok<MathRow, MathError>).value;
      expect(row.length, 2, reason: text);
    }
  });

  test('the value is unchanged', () {
    for (final text in [
      '6.022e23',
      '1.6e-19',
      '2e3^2',
      'x2e3',
      '2e3x',
      '3!2e1',
    ]) {
      final tokens =
          (LinearLexer.tokenize(text) as Ok<List<Token>, MathError>).value;
      final statement =
          (Parser.parse(tokens) as Ok<Statement, MathError>).value;
      expect(
        direct(rowOfStatement(statement)),
        toSExpr(statement),
        reason: text,
      );
    }
  });

  test('the notation survives copy and paste', () {
    final row = (fromLinear('6.022e23') as Ok<MathRow, MathError>).value;
    expect(toLinear(row), const Ok<String, MathError>('6.022E23'));
  });
}
