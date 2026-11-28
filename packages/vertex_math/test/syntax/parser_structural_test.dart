import 'package:test/test.dart';
import 'package:vertex_math/src/syntax/tokens.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Parser over hand-built structure tokens (the structural half of the
/// parser, independent of the editor's tokenizer).
void main() {
  SlotStream slot(List<Token> tokens) => SlotStream(tokens);
  NumberTok num(int v) => NumberTok(RationalValue.fromInt(v));
  NameTok name(String n) => NameTok(n);

  Statement parseOk(
    List<Token> tokens, {
    Set<String> userFunctions = const {},
  }) {
    final r = Parser.parse(tokens, userFunctions: userFunctions);
    expect(r, isA<Ok<Statement, MathError>>(), reason: '$r');
    return (r as Ok<Statement, MathError>).value;
  }

  MathError parseErr(
    List<Token> tokens, {
    Set<String> userFunctions = const {},
  }) {
    final r = Parser.parse(tokens, userFunctions: userFunctions);
    expect(r, isA<Err<Statement, MathError>>(), reason: '$r');
    return (r as Err<Statement, MathError>).error;
  }

  group('structure tokens', () {
    test('fraction', () {
      final s = parseOk([
        FractionTok(
          slot([num(1)]),
          slot([name('x'), const OpTok(OpKind.plus), num(2)]),
        ),
      ]);
      expect(toSExpr(s), '(/ 1 (+ x 2))');
    });

    test('empty fraction slot → incomplete', () {
      final e = parseErr([
        FractionTok(slot([num(1)]), slot([])),
      ]);
      expect(e, isA<IncompleteExpression>());
    });

    test('a power binds to the left', () {
      final s = parseOk([
        name('x'),
        SupTok(slot([num(2)])),
      ]);
      expect(toSExpr(s), '(^ x 2)');
    });

    test('Sup without a base → error', () {
      expect(
        parseErr([
          SupTok(slot([num(2)])),
        ]),
        isA<UnexpectedToken>(),
      );
    });

    test('SciExp folds integer exponents', () {
      final s = parseOk([
        num(15),
        SciExpTok(slot([num(3)])),
      ]);
      expect(toSExpr(s), '15000');
      final neg = parseOk([
        num(15),
        SciExpTok(slot([const OpTok(OpKind.minus), num(3)])),
      ]);
      expect(toSExpr(neg), '3/200');
    });

    test('SciExp resolves non-integer exponents', () {
      final tokens = [
        num(2),
        SciExpTok(slot([NumberTok(RationalValue(BigInt.from(5), BigInt.two))])),
      ];
      final s = parseOk(tokens);
      expect(toSExpr(s), '(* 2 (^ 10 5/2))');
    });

    test('SciExp without a number → error', () {
      expect(
        parseErr([
          name('x'),
          SciExpTok(slot([num(2)])),
        ]),
        isA<UnexpectedToken>(),
      );
      expect(
        parseErr([
          SciExpTok(slot([num(2)])),
        ]),
        isA<UnexpectedToken>(),
      );
    });

    test('roots', () {
      expect(
        toSExpr(
          parseOk([
            RootTok(null, slot([num(2)])),
          ]),
        ),
        '(sqrt 2)',
      );
      expect(
        toSExpr(
          parseOk([
            RootTok(slot([num(3)]), slot([num(8)])),
          ]),
        ),
        '(root 3 8)',
      );
    });

    test('parenthesis and absolute value', () {
      expect(
        toSExpr(
          parseOk([
            ParenTok(slot([num(1)])),
          ]),
        ),
        '1',
      );
      expect(
        toSExpr(
          parseOk([
            AbsTok(slot([name('x')])),
          ]),
        ),
        '(abs x)',
      );
    });

    test('FuncTok builtin and user', () {
      expect(
        toSExpr(
          parseOk([
            FuncTok(const BuiltinRef('sin'), [
              slot([name('x')]),
            ]),
          ]),
        ),
        '(sin x)',
      );
      expect(
        toSExpr(
          parseOk([
            FuncTok(const UserFunctionRef('f'), [
              slot([num(2)]),
            ]),
          ]),
        ),
        '(user:f 2)',
      );
      expect(
        toSExpr(
          parseOk([
            FuncTok(const BuiltinRef('log_base'), [
              slot([name('x')]),
            ], base: slot([num(2)])),
          ]),
        ),
        '(log_base 2 x)',
      );
    });

    test('FuncTok errors', () {
      expect(
        parseErr([
          FuncTok(const BuiltinRef('sin'), [
            slot([num(1)]),
            slot([num(2)]),
          ]),
        ]),
        isA<InvalidArgument>(),
      );
      expect(
        parseErr([
          FuncTok(const BuiltinRef('keineFunktion'), [
            slot([num(1)]),
          ]),
        ]),
        isA<UnexpectedToken>(),
      );
      expect(
        parseErr([
          FuncTok(const BuiltinRef('log_base'), [
            slot([num(1)]),
          ]),
        ]),
        isA<InvalidArgument>(),
      );
      expect(
        parseErr([
          FuncTok(const UserFunctionRef('f'), [
            slot([num(1)]),
            slot([num(2)]),
          ]),
        ]),
        isA<InvalidArgument>(),
      );
    });

    test('definition head from the editor', () {
      final s = parseOk([
        const UserfuncHeadTok('f'),
        const OpTok(OpKind.assign),
        name('x'),
      ]);
      expect(toSExpr(s), '(defun f x x)');
    });

    test('slot with leftovers → error', () {
      final e = parseErr([
        ParenTok(slot([num(1), num(2)])),
      ]);
      expect(e, isA<UnexpectedToken>());
    });
  });

  group('linear special cases', () {
    test('root prefix', () {
      final tokens =
          (LinearLexer.tokenize('√2+3') as Ok<List<Token>, MathError>).value;
      expect(toSExpr(parseOk(tokens)), '(+ (sqrt 2) 3)');
    });

    test('unary plus is the identity', () {
      final tokens =
          (LinearLexer.tokenize('+2') as Ok<List<Token>, MathError>).value;
      expect(toSExpr(parseOk(tokens)), '2');
    });

    test('a digit after a variable/structure multiplies', () {
      List<Token> t(String s) =>
          (LinearLexer.tokenize(s) as Ok<List<Token>, MathError>).value;
      expect(toSExpr(parseOk(t('x2'))), '(*i x 2)');
      expect(toSExpr(parseOk(t('3!2'))), '(*i (! 3) 2)');
      expect(toSExpr(parseOk(t('2(3)'))), '(*i 2 3)');
    });

    test('a number after a number is an error', () {
      List<Token> t(String s) =>
          (LinearLexer.tokenize(s) as Ok<List<Token>, MathError>).value;
      expect(parseErr(t('2 3')), isA<UnexpectedToken>());
      expect(parseErr(t('2^3 4')), isA<UnexpectedToken>());
    });

    test('open operators', () {
      List<Token> t(String s) =>
          (LinearLexer.tokenize(s) as Ok<List<Token>, MathError>).value;
      expect(parseErr(t('2^')), isA<IncompleteExpression>());
      expect(parseErr(t('2*')), isA<IncompleteExpression>());
      expect(parseErr(t('-')), isA<IncompleteExpression>());
    });

    test('call errors', () {
      List<Token> t(String s) =>
          (LinearLexer.tokenize(s) as Ok<List<Token>, MathError>).value;
      expect(parseErr(t('rand(2)')), isA<InvalidArgument>());
      expect(parseErr(t('sin()')), isA<IncompleteExpression>());
      expect(parseErr(t('sqrt(1;2)')), isA<InvalidArgument>());
      expect(parseErr(t('sqrt')), isA<UnexpectedToken>());
      expect(parseErr(t('root(2)')), isA<InvalidArgument>());
      expect(parseErr(t('root(2;3;4)')), isA<InvalidArgument>());
      expect(parseErr(t('root(2,3,4)')), isA<UnexpectedToken>());
      expect(parseErr(t('root()')), isA<IncompleteExpression>());
      expect(parseErr(t('root(2,)')), isA<IncompleteExpression>());
    });

    test('definition errors', () {
      List<Token> t(String s) =>
          (LinearLexer.tokenize(s) as Ok<List<Token>, MathError>).value;
      expect(parseErr(t('pi := 3')), isA<InvalidDefinition>());
      expect(parseErr(t('2 := 3')), isA<UnexpectedToken>());
      expect(parseErr(t('a := ')), isA<IncompleteExpression>());
      expect(
        parseErr([const UserfuncHeadTok('f'), const OpTok(OpKind.assign)]),
        isA<IncompleteExpression>(),
      );
    });

    test('empty statement', () {
      expect(Parser.parse([]), isA<Err<Statement, MathError>>());
    });
  });

  group('errors and special tokens', () {
    test('ValueChipTok becomes ValueLit', () {
      final s = parseOk([ValueChipTok(RationalValue.fromInt(2))]);
      expect(toSExpr(s), 'chip(2)');
    });

    test('invalid start of expression → UnexpectedToken', () {
      expect(parseErr([const RParenTok()]), isA<UnexpectedToken>());
      expect(parseErr([const ArgSepTok()]), isA<UnexpectedToken>());
      expect(parseErr([const OpTok(OpKind.times)]), isA<UnexpectedToken>());
      expect(
        parseErr([const PostfixTok(PostfixKind.factorial)]),
        isA<UnexpectedToken>(),
      );
      expect(parseErr([const UserfuncHeadTok('f')]), isA<UnexpectedToken>());
    });

    test('leftover tokens after the expression → UnexpectedToken', () {
      expect(parseErr([num(1), const RParenTok()]), isA<UnexpectedToken>());
      expect(
        parseErr([num(2), const RParenTok(), name('x')]),
        isA<UnexpectedToken>(),
      );
    });

    test('open parenthesis → incomplete', () {
      expect(
        parseErr([const LParenTok(), num(1)]),
        isA<IncompleteExpression>(),
      );
    });

    test('separator in a group parenthesis → UnexpectedToken', () {
      expect(
        parseErr([const LParenTok(), num(1), const ArgSepTok(), num(2)]),
        isA<UnexpectedToken>(),
      );
    });

    test('linear function definition without a body → incomplete', () {
      expect(
        parseErr([
          name('f'),
          const LParenTok(),
          name('x'),
          const RParenTok(),
          const OpTok(OpKind.assign),
        ]),
        isA<IncompleteExpression>(),
      );
    });

    test('rand( without closing → incomplete', () {
      expect(
        parseErr([name('rand'), const LParenTok()]),
        isA<IncompleteExpression>(),
      );
    });

    test('f(1;2) linear with an environment function → arity', () {
      final tokens =
          (LinearLexer.tokenize('f(1;2)') as Ok<List<Token>, MathError>).value;
      expect(parseErr(tokens, userFunctions: {'f'}), isA<InvalidArgument>());
    });

    test('unknown multi-letter name → UnexpectedToken', () {
      expect(parseErr([name('xyz')]), isA<UnexpectedToken>());
    });

    test('open calls → incomplete', () {
      expect(
        parseErr([name('sin'), const LParenTok(), num(1)]),
        isA<IncompleteExpression>(),
      );
      expect(
        parseErr([name('sqrt'), const LParenTok(), num(1)]),
        isA<IncompleteExpression>(),
      );
      expect(
        parseErr([name('root'), const LParenTok(), num(2)]),
        isA<IncompleteExpression>(),
      );
      expect(
        parseErr([
          name('root'),
          const LParenTok(),
          num(2),
          const ArgSepTok(),
          num(3),
        ]),
        isA<IncompleteExpression>(),
      );
    });

    test('leftover tokens in a slot → UnexpectedToken', () {
      expect(
        parseErr([
          FractionTok(slot([num(1), const RParenTok()]), slot([num(2)])),
        ]),
        isA<UnexpectedToken>(),
      );
    });

    test('open user call → incomplete', () {
      expect(
        parseErr([name('f'), const LParenTok(), num(1)], userFunctions: {'f'}),
        isA<IncompleteExpression>(),
      );
    });

    test('foreign trailers in calls → UnexpectedToken', () {
      const trailer = UserfuncHeadTok('g');
      expect(
        parseErr(
          [name('f'), const LParenTok(), num(1), trailer, const RParenTok()],
          userFunctions: {'f'},
        ),
        isA<UnexpectedToken>(),
      );
      expect(
        parseErr([
          name('sin'),
          const LParenTok(),
          num(1),
          trailer,
          const RParenTok(),
        ]),
        isA<UnexpectedToken>(),
      );
      expect(
        parseErr([
          name('sqrt'),
          const LParenTok(),
          num(1),
          trailer,
          const RParenTok(),
        ]),
        isA<UnexpectedToken>(),
      );
      expect(
        parseErr([
          name('root'),
          const LParenTok(),
          num(1),
          trailer,
          const RParenTok(),
        ]),
        isA<UnexpectedToken>(),
      );
      expect(
        parseErr([
          name('root'),
          const LParenTok(),
          num(1),
          const ArgSepTok(),
          num(2),
          trailer,
          const RParenTok(),
        ]),
        isA<UnexpectedToken>(),
      );
    });

    test('error texts for all operator/postfix kinds', () {
      String foundOf(List<Token> tokens) =>
          (parseErr(tokens) as UnexpectedToken).found ?? '?';
      expect(foundOf([const OpTok(OpKind.div)]), '÷');
      expect(foundOf([const OpTok(OpKind.caret)]), '^');
      expect(foundOf([const OpTok(OpKind.assign)]), '≔');
      expect(foundOf([const PostfixTok(PostfixKind.percent)]), '%');
      expect(foundOf([const PostfixTok(PostfixKind.degree)]), '°');
    });

    test('empty input → incomplete', () {
      expect(parseErr([]), isA<IncompleteExpression>());
    });
  });
}
