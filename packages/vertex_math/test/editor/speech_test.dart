import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

void main() {
  group('toSpeech', () {
    test('concept example: fraction', () {
      final row = MathRow([
        FractionNode(numerator: rowOf('1'), denominator: rowOf('x+2')),
      ]);
      expect(
        toSpeech(row),
        'fraction, numerator 1, denominator x plus 2, end of fraction',
      );
    });

    test('numbers, operators, letters', () {
      // A digit sequence is one number, not single digits.
      expect(toSpeech(rowOf('12')), '12');
      expect(toSpeech(rowOf('90+105')), '90 plus 105');
      expect(toSpeech(rowOf('4,5')), '4.5');
      expect(toSpeech(rowOf('4.5')), '4.5');
      expect(toSpeech(rowOf('2×x+1')), '2 times x plus 1');
      expect(toSpeech(rowOf('3−2')), '3 minus 2');
      expect(toSpeech(rowOf('8÷4')), '8 divided by 4');
      expect(toSpeech(rowOf('a=b')), 'a equals b');
    });

    test('symbols', () {
      for (final entry in {
        SymbolKind.pi: 'pi',
        SymbolKind.e: 'e',
        SymbolKind.ans: 'ans',
        SymbolKind.assign: 'defined as',
        SymbolKind.degree: 'degrees',
        SymbolKind.percent: 'percent',
        SymbolKind.factorial: 'factorial',
      }.entries) {
        expect(toSpeech(MathRow([SymbolNode(entry.key)])), entry.value);
      }
    });

    test('functions from the registry', () {
      MathRow call(String id) => MathRow([
        FuncNode(function: FunctionRef.parse(id), args: [rowOf('x')]),
      ]);
      expect(toSpeech(call('sin')), 'sine of x');
      expect(toSpeech(call('log')), 'logarithm of x');
      expect(toSpeech(call('nCr')), 'n choose r of x');
      expect(
        toSpeech(
          MathRow([
            FuncNode(
              function: const BuiltinRef('max'),
              args: [rowOf('1'), rowOf('2')],
            ),
          ]),
        ),
        'maximum of 1, 2',
      );
      expect(toSpeech(call('user:f')), 'f of x');
    });

    test('structures', () {
      expect(
        toSpeech(MathRow([SupNode(exponent: rowOf('2'))])),
        'to the power of 2',
      );
      expect(toSpeech(MathRow([RootNode(radicand: rowOf('9'))])), 'root of 9');
      expect(
        toSpeech(MathRow([RootNode(index: rowOf('3'), radicand: rowOf('8'))])),
        'root, index 3, of 8',
      );
      expect(
        toSpeech(MathRow([ParenNode(content: rowOf('1'))])),
        'open parenthesis 1 close parenthesis',
      );
      expect(
        toSpeech(MathRow([AbsNode(content: rowOf('x'))])),
        'absolute value of x',
      );
      expect(
        toSpeech(MathRow([SciExpNode(exponent: rowOf('3'))])),
        'times 10 to the 3',
      );
    });

    test('empty', () {
      expect(toSpeech(const MathRow([])), 'empty');
      expect(
        toSpeech(MathRow([FractionNode()])),
        'fraction, numerator empty, denominator empty, end of fraction',
      );
    });

    test('value chip is short', () {
      expect(toSpeech(MathRow([ValueChipNode(value: RealValue(2))])), '2');
      expect(
        toSpeech(MathRow([ValueChipNode(value: RealValue(1.41421356))])),
        '1.414',
      );
    });
  });

  group('registry speech names', () {
    test('every builtin has a spoken name', () {
      for (final b in Builtins.all) {
        expect(b.speech, isNotEmpty, reason: b.id);
      }
    });
  });
}
