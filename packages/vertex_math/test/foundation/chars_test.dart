import 'package:test/test.dart';
import 'package:vertex_math/src/editor/base_literal.dart';
import 'package:vertex_math/src/foundation/chars.dart';
import 'package:vertex_math/src/syntax/tokens.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  group('character classes', () {
    test('accept exactly one character of the class', () {
      expect(isDigitChar('0') && isDigitChar('9'), isTrue);
      expect(isDigitChar('a') || isDigitChar('12') || isDigitChar(''), isFalse);
      expect(isLowerChar('a') && isLowerChar('z'), isTrue);
      expect(isLowerChar('A') || isLowerChar('ab') || isLowerChar(''), isFalse);
      expect(
        isDigitOrSeparatorChar('.') && isDigitOrSeparatorChar(','),
        isTrue,
      );
      expect(isDigitOrSeparatorChar('+'), isFalse);
      for (final c in ['+', '−', '×', '÷']) {
        expect(isOperatorChar(c), isTrue, reason: c);
      }
      expect(isOperatorChar('-') || isOperatorChar('*'), isFalse);
    });
  });

  group('base literals in editor rows are lower case', () {
    MathRow chars(String text) =>
        MathRow([for (final c in text.split('')) CharNode(c)]);

    test('upper-case prefixes and digits are not part of a literal', () {
      // Editor rows never hold upper-case letters (insertChar and JSON
      // reject them); a hand-built one is an unknown character, not a
      // silently accepted literal.
      expect(baseOfPrefix('X'), isNull);
      expect(
        scanBaseLiteral(chars('0X1'), 0),
        const Ok<BaseLiteral?, String>(null),
      );
      expect(tokenizeRow(chars('0X1')).isErr, isTrue);
      expect(isDigitOfBase('F', 16), isFalse);
      expect(isDigitOfBase('f', 16), isTrue);
    });

    test('the linear lexer still accepts upper case', () {
      final tokens =
          (LinearLexer.tokenize('0XFF') as Ok<List<Token>, MathError>).value;
      expect((tokens.single as NumberTok).value, RationalValue.fromInt(255));
    });
  });

  group('base literal digits', () {
    ({int end, String? invalid}) scan(String text, int radix) =>
        scanBaseDigits(0, radix, (i) => i < text.length ? text[i] : null);

    test('hex characters and their values', () {
      expect('09afAF'.split('').every(isHexChar), isTrue);
      expect(['g', 'G', '.', '', '12'].any(isHexChar), isFalse);
      expect('09afAF'.split('').map(hexDigitValue), [0, 9, 10, 15, 10, 15]);
      expect('bBoOxX'.split('').map(radixOfBasePrefix), [2, 2, 8, 8, 16, 16]);
      expect(radixOfBasePrefix('d'), isNull);
    });

    test('valid digits up to the end or a foreign character', () {
      expect(scan('1011', 2), (end: 4, invalid: null));
      expect(scan('17+2', 8), (end: 2, invalid: null));
      expect(scan('fFz', 16), (end: 2, invalid: null));
      expect(scan('', 16), (end: 0, invalid: null));
    });

    test('a letter outside the base ends the literal', () {
      expect(scan('10a', 2), (end: 2, invalid: null));
      expect(scan('7f', 8), (end: 1, invalid: null));
    });

    test('a decimal digit outside the base is invalid', () {
      expect(scan('12', 2), (end: 1, invalid: '2'));
      expect(scan('8', 8), (end: 0, invalid: '8'));
    });
  });
}
