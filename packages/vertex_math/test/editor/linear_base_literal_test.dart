import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

/// Base prefixes (`0b`/`0o`/`0x`) must neither appear nor change
/// meaning when a row is written as text or built from an AST.
void main() {
  MathRow chars(String text) =>
      MathRow([for (final c in text.split('')) CharNode(c)]);

  String direct(MathRow row) {
    final tokens = (tokenizeRow(row) as Ok<List<Token>, MathError>).value;
    return toSExpr((Parser.parse(tokens) as Ok<Statement, MathError>).value);
  }

  String viaLinear(MathRow row) {
    final text = (toLinear(row) as Ok<String, MathError>).value;
    return direct((fromLinear(text) as Ok<MathRow, MathError>).value);
  }

  group('base literal with ×10ⁿ', () {
    MathRow sci(String mantissa, String exponent) => MathRow([
      ...chars(mantissa).nodes,
      SciExpNode(exponent: chars(exponent)),
    ]);

    test('the mantissa is written in decimal', () {
      expect(toLinear(sci('0x2', '9')), const Ok<String, MathError>('2E9'));
      expect(toLinear(sci('0b11', '2')), const Ok<String, MathError>('3E2'));
      expect(toLinear(sci('0o17', '−1')), const Ok<String, MathError>('15E-1'));
    });

    test('the value survives the round trip', () {
      for (final row in [sci('0x2', '9'), sci('0b11', '2'), sci('0xff', 'a')]) {
        expect(viaLinear(row), direct(row));
      }
      expect(direct(sci('0x2', '9')), '2000000000');
    });
  });

  group('zero before a prefix letter', () {
    test('a lone separator does not become a base prefix', () {
      for (final text in ['.x5', ',b1', '.o7', '2+.xf', '0x.', '0b,']) {
        final row = chars(text);
        expect(viaLinear(row), direct(row), reason: text);
      }
      expect(toLinear(chars('.x5')), const Ok<String, MathError>('(0)x5'));
    });

    test('a row from an AST does not form a base literal', () {
      for (final text in ['00xd', '0 x d', '0.0b1', '0 o 7 f', '2+0 x a']) {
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

    test('a chip after a prefix letter does not complete a literal', () {
      MathRow withChip(String text, Value chip) =>
          MathRow([...chars(text).nodes, ValueChipNode(value: chip)]);
      final one = RationalValue.fromInt(1);
      // 0·b·1, not the binary literal 0b1.
      expect(
        toLinear(withChip('0b', one)),
        const Ok<String, MathError>('0b(1)'),
      );
      expect(viaLinear(withChip('0b', one)), '(*i (*i 0 b) 1)');
      expect(viaLinear(withChip('0xa', one)), '(*i 10 1)');
      // 8.3 is no binary digit: the text must still be readable.
      final real = withChip('0b', RealValue(8.3));
      expect(toLinear(real), const Ok<String, MathError>('0b(8.3)'));
      expect(viaLinear(real), '(*i (*i 0 b) 83/10)');
      final afterChip = MathRow([
        ValueChipNode(value: RationalValue(BigInt.from(5), BigInt.two)),
        ...withChip('0x', RealValue(1.5)).nodes,
      ]);
      expect(toLinear(afterChip), const Ok<String, MathError>('(5/2)0x(1.5)'));
      expect(viaLinear(afterChip), '(*i (*i (*i (/ 5 2) 0) x) 3/2)');
      // Not after a longer number: `10x` is no prefix.
      expect(
        toLinear(withChip('10x', one)),
        const Ok<String, MathError>('10x1'),
      );
    });

    test('a real base literal is kept', () {
      expect(toLinear(chars('0x5')), const Ok<String, MathError>('0x5'));
      expect(direct(chars('0x5')), '5');
    });
  });

  group('hex literal before a name or chip', () {
    final rows = <String, MathRow>{
      'user function f': MathRow([
        ...chars('0x157').nodes,
        FuncNode(function: const UserFunctionRef('f'), args: [chars('5')]),
      ]),
      'builtin cos': MathRow([
        ...chars('0x1f').nodes,
        FuncNode(function: const BuiltinRef('cos'), args: [chars('5')]),
      ]),
      'absolute value': MathRow([
        ...chars('0xa').nodes,
        AbsNode(content: chars('5')),
      ]),
      'symbol e': MathRow([
        ...chars('0x15').nodes,
        const SymbolNode(SymbolKind.e),
      ]),
    };
    for (final entry in rows.entries) {
      test(entry.key, () {
        final text = (toLinear(entry.value) as Ok<String, MathError>).value;
        final back = (fromLinear(
          text,
          userFunctions: {'f'},
        ) as Ok<MathRow, MathError>).value;
        expect(direct(back), direct(entry.value), reason: text);
      });
    }

    test('a chip after hex letters stays a factor', () {
      final row = MathRow([
        ...chars('0x1f').nodes,
        ValueChipNode(value: RationalValue.fromInt(5)),
      ]);
      expect(toLinear(row), const Ok<String, MathError>('0x1f(5)'));
    });
  });
}
