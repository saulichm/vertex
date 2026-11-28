import 'package:test/test.dart';
import 'package:vertex_math/src/syntax/tokens.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Tokenizer: editor row → parser tokens, including paths and errors.
void main() {
  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  List<Token> okOf(Result<List<Token>, MathError> r) {
    expect(r, isA<Ok<List<Token>, MathError>>(), reason: '$r');
    return (r as Ok<List<Token>, MathError>).value;
  }

  MathError errOf(Result<List<Token>, MathError> r) {
    expect(r, isA<Err<List<Token>, MathError>>(), reason: '$r');
    return (r as Err<List<Token>, MathError>).error;
  }

  /// Tokenizer + parser in one step (S-expression or error).
  Object sexprOf(MathRow row) {
    final tokens = okOf(tokenizeRow(row));
    final parsed = Parser.parse(tokens);
    if (parsed is Err<Statement, MathError>) return parsed.error;
    return toSExpr((parsed as Ok<Statement, MathError>).value);
  }

  group('numbers and leaves', () {
    test('digit sequences become one number', () {
      expect(sexprOf(chars('12')), '12');
      expect(sexprOf(chars('1.5')), '3/2');
      expect(sexprOf(chars('1,5')), '3/2');
      expect(sexprOf(chars('.5')), '1/2');
      expect(sexprOf(chars('5.')), '5');
      expect(sexprOf(chars('.')), '0');
    });

    test('a double separator is an error with a path', () {
      final row = chars('1.5.2');
      final err = errOf(tokenizeRow(row));
      expect(err, isA<UnexpectedToken>());
      expect((err as UnexpectedToken).found, '.');
      expect(err.at, EditorPath());
      // Also in slots, with a slot path.
      final nested = MathRow([ParenNode(content: chars('1,2,3'))]);
      final err2 = errOf(tokenizeRow(nested));
      expect(err2, isA<UnexpectedToken>());
      expect(err2.at, EditorPath([const PathStep(0, 0)]));
    });

    test('operators and letters', () {
      expect(sexprOf(chars('a+b')), '(+ a b)');
      expect(sexprOf(chars('a−b')), '(- a b)');
      expect(sexprOf(chars('a×b')), '(* a b)');
      expect(sexprOf(chars('a÷b')), '(÷ a b)');
      expect(sexprOf(chars('ab')), '(*i a b)');
    });

    test('symbols', () {
      MathRow sym(SymbolKind k) => MathRow([SymbolNode(k)]);
      expect(sexprOf(sym(SymbolKind.pi)), 'pi');
      expect(sexprOf(sym(SymbolKind.e)), 'e');
      expect(sexprOf(sym(SymbolKind.ans)), 'ans');
      expect(
        sexprOf(
          MathRow([CharNode('a'), sym(SymbolKind.assign)[0], CharNode('5')]),
        ),
        '(def a 5)',
      );
      expect(
        sexprOf(MathRow([CharNode('3'), sym(SymbolKind.degree)[0]])),
        '(° 3)',
      );
      expect(
        sexprOf(MathRow([CharNode('5'), sym(SymbolKind.percent)[0]])),
        '(% 5)',
      );
      expect(
        sexprOf(MathRow([CharNode('3'), sym(SymbolKind.factorial)[0]])),
        '(! 3)',
      );
    });

    test('unknown characters are errors', () {
      final err = errOf(tokenizeRow(chars('A')));
      expect(err, isA<UnexpectedToken>());
      expect((err as UnexpectedToken).found, 'A');
    });

    test('value chip', () {
      final row = MathRow([
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ]);
      expect(sexprOf(row), 'chip(1/3)');
    });
  });

  group('base literals', () {
    test('prefix sequences become one number token', () {
      expect(sexprOf(chars('0xaf')), '175');
      expect(sexprOf(chars('0b101')), '5');
      expect(sexprOf(chars('0o17')), '15');
      expect(sexprOf(chars('0xff+1')), '(+ 255 1)');
    });

    test('an invalid digit is an error', () {
      final err = errOf(tokenizeRow(chars('0b12')));
      expect(err, isA<UnexpectedToken>());
      expect((err as UnexpectedToken).found, '2');
    });

    test('fallbacks like the linear lexer', () {
      expect(sexprOf(chars('0x')), '(*i 0 x)');
      expect(sexprOf(chars('0b10x')), '(*i 2 x)');
      expect(sexprOf(chars('a0x1')), '(*i a 1)');
      expect(sexprOf(chars('00x1')), '(*i (*i 0 x) 1)');
      expect(sexprOf(chars('1.0x1')), '(*i (*i 1 x) 1)');
    });
  });

  group('structures', () {
    test('fraction, power, parenthesis, absolute value', () {
      expect(
        sexprOf(
          MathRow([
            FractionNode(numerator: chars('1'), denominator: chars('x')),
          ]),
        ),
        '(/ 1 x)',
      );
      expect(
        sexprOf(MathRow([CharNode('x'), SupNode(exponent: chars('2'))])),
        '(^ x 2)',
      );
      expect(sexprOf(MathRow([ParenNode(content: chars('a+b'))])), '(+ a b)');
      expect(sexprOf(MathRow([AbsNode(content: chars('x'))])), '(abs x)');
    });

    test('roots', () {
      expect(sexprOf(MathRow([RootNode(radicand: chars('x'))])), '(sqrt x)');
      expect(
        sexprOf(MathRow([RootNode(index: chars('3'), radicand: chars('x'))])),
        '(root 3 x)',
      );
    });

    test('functions and base', () {
      expect(
        sexprOf(
          MathRow([
            FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
          ]),
        ),
        '(sin x)',
      );
      expect(
        sexprOf(
          MathRow([
            FuncNode(
              function: const BuiltinRef('log_base'),
              base: chars('2'),
              args: [chars('x')],
            ),
          ]),
        ),
        '(log_base 2 x)',
      );
      expect(
        sexprOf(MathRow([FuncNode(function: const BuiltinRef('rand'))])),
        '(rand )',
      );
      expect(
        sexprOf(
          MathRow([
            FuncNode(function: const UserFunctionRef('f'), args: [chars('2')]),
          ]),
        ),
        '(user:f 2)',
      );
    });

    test('power of ten folds', () {
      expect(
        sexprOf(MathRow([CharNode('2'), SciExpNode(exponent: chars('3'))])),
        '2000',
      );
    });

    test('token paths point to rows', () {
      final row = MathRow([CharNode('1'), ParenNode(content: chars('2'))]);
      final tokens = okOf(tokenizeRow(row));
      expect(tokens[0].path, EditorPath());
      final paren = tokens[1] as ParenTok;
      expect(paren.path, EditorPath());
      expect(paren.content.path, EditorPath([const PathStep(1, 0)]));
      expect(paren.content.tokens[0].path, paren.content.path);
    });
  });

  group('definitions', () {
    MathRow headRow(String arg) => MathRow([
      FuncNode(function: const UserFunctionRef('f'), args: [chars(arg)]),
      const SymbolNode(SymbolKind.assign),
      ...chars('x+1').nodes,
    ]);

    test('function head with x', () {
      expect(sexprOf(headRow('x')), '(defun f x (+ x 1))');
    });

    test('no head without x or without assignment', () {
      // Different argument: call + ≔ → parser error.
      final badArg = sexprOf(headRow('y'));
      expect(badArg, isA<UnexpectedToken>());
      // No ≔: a normal call.
      expect(
        sexprOf(
          MathRow([
            FuncNode(function: const UserFunctionRef('f'), args: [chars('x')]),
          ]),
        ),
        '(user:f x)',
      );
      // Head in a slot: error (definitions only at the top).
      final nested = MathRow([ParenNode(content: headRow('x'))]);
      expect(sexprOf(nested), isA<UnexpectedToken>());
    });

    test('variable definition', () {
      expect(
        sexprOf(
          MathRow([
            CharNode('a'),
            const SymbolNode(SymbolKind.assign),
            CharNode('5'),
          ]),
        ),
        '(def a 5)',
      );
    });
  });

  group('empty slots', () {
    test('an empty slot is incomplete with a slot path', () {
      final row = MathRow([
        FuncNode(function: const BuiltinRef('sin'), args: [const MathRow()]),
      ]);
      final tokens = okOf(tokenizeRow(row));
      final parsed = Parser.parse(tokens);
      expect(parsed, isA<Err<Statement, MathError>>());
      final err = (parsed as Err<Statement, MathError>).error;
      expect(err, isA<IncompleteExpression>());
      expect(err.at, EditorPath([const PathStep(0, 0)]));
    });
  });
}
