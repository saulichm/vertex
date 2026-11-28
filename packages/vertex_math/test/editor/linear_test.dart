import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

/// Appendix A.3: [toLinear]/[fromLinear] and [astToRow]/[statementToRow].
void main() {
  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  String lin(MathRow row) {
    final r = toLinear(row);
    expect(r, isA<Ok<String, MathError>>(), reason: '$r');
    return (r as Ok<String, MathError>).value;
  }

  MathError linErr(MathRow row) {
    final r = toLinear(row);
    expect(r, isA<Err<String, MathError>>(), reason: '$r');
    return (r as Err<String, MathError>).error;
  }

  MathRow fromOk(String linear, {Set<String> userFunctions = const {}}) {
    final r = fromLinear(linear, userFunctions: userFunctions);
    expect(r, isA<Ok<MathRow, MathError>>(), reason: '$r');
    return (r as Ok<MathRow, MathError>).value;
  }

  MathError fromErr(String linear) {
    final r = fromLinear(linear);
    expect(r, isA<Err<MathRow, MathError>>(), reason: '$r');
    return (r as Err<MathRow, MathError>).error;
  }

  /// S-expression of the direct route row → tokenizer → parser.
  Object directSexr(MathRow row) {
    final tokens = tokenizeRow(row);
    if (tokens is Err<List<Token>, MathError>) return tokens.error;
    final parsed = Parser.parse((tokens as Ok<List<Token>, MathError>).value);
    if (parsed is Err<Statement, MathError>) return parsed.error;
    return toSExpr((parsed as Ok<Statement, MathError>).value);
  }

  group('toLinear canonical (A.3)', () {
    test('numbers, operators, letters', () {
      expect(lin(chars('12')), '12');
      expect(lin(chars('1,5')), '1.5');
      expect(lin(chars('a+b')), 'a+b');
      expect(lin(chars('a−b')), 'a-b');
      expect(lin(chars('a×b')), 'a*b');
      expect(lin(chars('a÷b')), 'a/b');
      expect(lin(chars('x')), 'x');
      // Break up letter runs (do not create function names).
      expect(lin(chars('ab')), 'a b');
      expect(lin(chars('sin')), 's i n');
    });

    test('base literals stay one segment', () {
      expect(lin(chars('0xaf')), '0xaf');
      expect(lin(chars('0b101')), '0b101');
      expect(lin(chars('0o17')), '0o17');
      expect(lin(chars('2+0xff')), '2+0xff');
      expect(lin(chars('0b10x')), '0b10x');
      expect(lin(chars('0x')), '0x');
    });

    test('invalid base digit is an error', () {
      final err = linErr(chars('0b12'));
      expect(err, isA<UnexpectedToken>());
      expect((err as UnexpectedToken).found, '2');
    });

    test('symbols and definitions', () {
      MathRow sym(SymbolKind k) => MathRow([SymbolNode(k)]);
      expect(lin(sym(SymbolKind.pi)), 'pi');
      expect(lin(sym(SymbolKind.e)), 'e');
      expect(lin(sym(SymbolKind.ans)), 'ans');
      expect(
        lin(MathRow([CharNode('a'), sym(SymbolKind.assign)[0], CharNode('5')])),
        'a := 5',
      );
      expect(lin(MathRow([CharNode('3'), sym(SymbolKind.degree)[0]])), '3°');
      expect(lin(MathRow([CharNode('5'), sym(SymbolKind.percent)[0]])), '5%');
      expect(lin(MathRow([CharNode('3'), sym(SymbolKind.factorial)[0]])), '3!');
      // Function head.
      expect(
        lin(
          MathRow([
            FuncNode(function: const UserFunctionRef('f'), args: [chars('x')]),
            const SymbolNode(SymbolKind.assign),
            ...chars('x+1').nodes,
          ]),
        ),
        'f(x) := x+1',
      );
    });

    test('fractions with parenthesis rules', () {
      MathRow frac(MathRow n, MathRow d) =>
          MathRow([FractionNode(numerator: n, denominator: d)]);
      expect(lin(frac(chars('1'), chars('x'))), '1/x');
      expect(lin(frac(chars('a+b'), chars('c'))), '(a+b)/c');
      expect(lin(frac(chars('x'), chars('a×b'))), 'x/(a*b)');
      expect(lin(frac(chars('x'), chars('−a'))), 'x/-a');
      expect(lin(frac(chars('−a'), chars('b'))), '-a/b');
      // A fraction in the denominator needs parentheses.
      expect(
        lin(
          frac(
            chars('x'),
            MathRow([
              FractionNode(numerator: chars('a'), denominator: chars('b')),
            ]),
          ),
        ),
        'x/(a/b)',
      );
    });

    test('empty groups become ()', () {
      MathRow frac(MathRow n, MathRow d) =>
          MathRow([FractionNode(numerator: n, denominator: d)]);
      expect(lin(frac(const MathRow(), const MathRow())), '()/()');
      expect(lin(frac(chars('1'), const MathRow())), '1/()');
      expect(lin(frac(const MathRow(), chars('x'))), '()/x');
      expect(lin(MathRow([CharNode('x'), SupNode()])), 'x^()');
    });

    test('powers', () {
      expect(
        lin(MathRow([CharNode('x'), SupNode(exponent: chars('2'))])),
        'x^2',
      );
      expect(
        lin(MathRow([CharNode('x'), SupNode(exponent: chars('n+1'))])),
        'x^(n+1)',
      );
      expect(
        lin(MathRow([CharNode('x'), SupNode(exponent: chars('2a'))])),
        'x^(2a)',
      );
      expect(
        lin(
          MathRow([
            ParenNode(content: chars('a+b')),
            SupNode(exponent: chars('2')),
          ]),
        ),
        '(a+b)^2',
      );
    });

    test('roots, parentheses, absolute values', () {
      expect(lin(MathRow([RootNode(radicand: chars('a'))])), 'sqrt(a)');
      expect(
        lin(MathRow([RootNode(index: chars('n'), radicand: chars('a'))])),
        'root(n, a)',
      );
      expect(lin(MathRow([ParenNode(content: chars('a'))])), '(a)');
      expect(lin(MathRow([AbsNode(content: chars('a'))])), 'abs(a)');
    });

    test('functions', () {
      expect(
        lin(
          MathRow([
            FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
          ]),
        ),
        'sin(x)',
      );
      expect(
        lin(
          MathRow([
            FuncNode(
              function: const BuiltinRef('nCr'),
              args: [chars('5'), chars('2')],
            ),
          ]),
        ),
        'nCr(5, 2)',
      );
      expect(
        lin(
          MathRow([
            FuncNode(
              function: const BuiltinRef('log_base'),
              base: chars('2'),
              args: [chars('x')],
            ),
          ]),
        ),
        'log_b(2, x)',
      );
      expect(
        lin(MathRow([FuncNode(function: const BuiltinRef('rand'))])),
        'rand()',
      );
      expect(
        lin(
          MathRow([
            FuncNode(function: const UserFunctionRef('f'), args: [chars('2')]),
          ]),
        ),
        'f(2)',
      );
    });

    test('powers of ten', () {
      expect(
        lin(MathRow([CharNode('5'), SciExpNode(exponent: chars('3'))])),
        '5E3',
      );
      expect(
        lin(
          MathRow([...chars('1.5').nodes, SciExpNode(exponent: chars('−3'))]),
        ),
        '1.5E-3',
      );
      // A non-integer exponent becomes multiplicative.
      expect(
        lin(MathRow([CharNode('2'), SciExpNode(exponent: chars('n+1'))])),
        '2*10^(n+1)',
      );
      // An empty exponent stays incomplete.
      expect(lin(MathRow([CharNode('2'), SciExpNode()])), '2*10^()');
      // Long exponents bypass the lexer clamp.
      expect(
        lin(MathRow([CharNode('1'), SciExpNode(exponent: chars('2000000'))])),
        '1*10^(2000000)',
      );
      // The folded form follows the parser (parentheses transparent, canonical).
      expect(
        lin(
          MathRow([
            CharNode('2'),
            SciExpNode(exponent: MathRow([ParenNode(content: chars('5'))])),
          ]),
        ),
        '2E5',
      );
      expect(
        lin(MathRow([CharNode('2'), SciExpNode(exponent: chars('007'))])),
        '2E7',
      );
      expect(
        lin(
          MathRow([
            CharNode('2'),
            SciExpNode(
              exponent: MathRow([
                CharNode('−'),
                ParenNode(content: chars('5')),
              ]),
            ),
          ]),
        ),
        '2E-5',
      );
      expect(
        lin(MathRow([CharNode('2'), SciExpNode(exponent: chars('2.5'))])),
        '2*10^(2.5)',
      );
      // 999999 < |e| ≤ 2^20: the parser folds, the lexer clamps, no text.
      expect(
        linErr(
          MathRow([CharNode('2'), SciExpNode(exponent: chars('1000000'))]),
        ),
        isA<UnexpectedToken>(),
      );
      expect(
        linErr(
          MathRow([CharNode('2'), SciExpNode(exponent: chars('−1000000'))]),
        ),
        isA<UnexpectedToken>(),
      );
      expect(
        linErr(
          MathRow([CharNode('2'), SciExpNode(exponent: chars('1048575'))]),
        ),
        isA<UnexpectedToken>(),
      );
      // Beyond 2^20 the parser resolves, and the text follows.
      expect(
        lin(MathRow([CharNode('2'), SciExpNode(exponent: chars('1048576'))])),
        '2*10^(1048576)',
      );
    });

    test('chips', () {
      MathRow chip(Value v) => MathRow([ValueChipNode(value: v)]);
      expect(lin(chip(RationalValue.fromInt(5))), '5');
      expect(lin(chip(RationalValue(BigInt.one, BigInt.from(3)))), '(1/3)');
      expect(lin(chip(RealValue(0.1))), '0.1');
      expect(lin(chip(RationalValue.fromInt(-5))), '(-5)');
      expect(
        lin(chip(RationalValue(BigInt.from(-7), BigInt.from(2)))),
        '(-7/2)',
      );
      // Chip after a number: parentheses against merging digits.
      expect(
        lin(
          MathRow([
            CharNode('2'),
            ValueChipNode(value: RationalValue.fromInt(3)),
          ]),
        ),
        '2(3)',
      );
      // Number after a fraction chip: parentheses around the chip.
      expect(
        lin(
          MathRow([
            ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
            CharNode('2'),
          ]),
        ),
        '(1/3)2',
      );
      // Fraction chip in the denominator: parentheses.
      expect(
        lin(
          MathRow([
            FractionNode(
              numerator: chars('x'),
              denominator: chip(RationalValue(BigInt.one, BigInt.from(3))),
            ),
          ]),
        ),
        'x/(1/3)',
      );
    });

    test('assignment in a slot is parenthesized', () {
      final assign = MathRow([
        CharNode('a'),
        const SymbolNode(SymbolKind.assign),
        CharNode('5'),
      ]);
      expect(
        lin(
          MathRow([FractionNode(numerator: assign, denominator: chars('x'))]),
        ),
        '(a := 5)/x',
      );
      // Direct and linear both fail honestly.
      expect(
        directSexr(
          MathRow([FractionNode(numerator: assign, denominator: chars('x'))]),
        ),
        isA<UnexpectedToken>(),
      );
      expect(fromErr('(a := 5)/x'), isA<UnexpectedToken>());
    });

    test('binding traps from the property tests', () {
      // `e` after a digit: no break into E notation.
      expect(
        lin(
          MathRow([
            CharNode('6'),
            const SymbolNode(SymbolKind.e),
            CharNode('1'),
          ]),
        ),
        '6 e1',
      );
      expect(directSexr(fromOk('6 e1')), '(*i (*i 6 e) 1)');
      // A lone separator counts as 0.
      expect(lin(chars('.')), '0');
      expect(directSexr(fromOk('0')), '0');
      // Implicit continuation after a power parenthesizes the base.
      expect(
        lin(
          MathRow([
            CharNode('x'),
            SupNode(exponent: chars('2')),
            CharNode('y'),
          ]),
        ),
        '(x^2)y',
      );
      expect(
        lin(
          MathRow([
            CharNode('x'),
            SupNode(exponent: chars('2')),
            ParenNode(content: chars('a')),
          ]),
        ),
        '(x^2)(a)',
      );
      // Implicit continuation after a fraction parenthesizes the fraction.
      expect(
        lin(
          MathRow([
            FractionNode(numerator: chars('a'), denominator: chars('b')),
            CharNode('x'),
          ]),
        ),
        '(a/b)x',
      );
      // Postfix after power and fraction.
      expect(
        lin(
          MathRow([
            CharNode('x'),
            SupNode(exponent: chars('2')),
            const SymbolNode(SymbolKind.percent),
          ]),
        ),
        '(x^2)%',
      );
      expect(
        lin(
          MathRow([
            FractionNode(numerator: chars('a'), denominator: chars('b')),
            const SymbolNode(SymbolKind.factorial),
          ]),
        ),
        '(a/b)!',
      );
      // Power chain is left-associative.
      expect(
        lin(
          MathRow([
            CharNode('x'),
            SupNode(exponent: chars('2')),
            SupNode(exponent: chars('3')),
          ]),
        ),
        '(x^2)^3',
      );
    });

    test('invalid rows are errors', () {
      expect(linErr(chars('1.5.2')), isA<UnexpectedToken>());
      expect(
        linErr(MathRow([CharNode('x'), SciExpNode(exponent: chars('2'))])),
        isA<UnexpectedToken>(),
      );
      expect(
        linErr(MathRow([SupNode(exponent: chars('2'))])),
        isA<UnexpectedToken>(),
      );
      expect(linErr(chars('A')), isA<UnexpectedToken>());
    });
  });

  group('fromLinear produces pretty trees (A.3)', () {
    test('base literals become decimal digits', () {
      expect(fromOk('0xaf'), chars('175'));
      expect(fromOk('0b101'), chars('5'));
      expect(fromOk('0o17'), chars('15'));
      expect(directSexr(fromOk('0xff+1')), '(+ 255 1)');
    });

    test('/ becomes a fraction, ^ a power, sqrt a root', () {
      expect(
        debugString(
          EditorState(root: fromOk('1/(x+2)'), cursor: Cursor(EditorPath(), 0)),
        ),
        r'|\frac{1}{x+2}',
      );
      expect(fromOk('a/b').nodes.first, isA<FractionNode>());
      final pow = fromOk('x^2');
      expect(pow.nodes[1], isA<SupNode>());
      expect(fromOk('a**n').nodes[1], isA<SupNode>());
      expect(fromOk('sqrt(a)').nodes.first, isA<RootNode>());
      expect(fromOk('√a').nodes.first, isA<RootNode>());
      expect(fromOk('|a|').nodes.first, isA<AbsNode>());
    });

    test('additional notations', () {
      expect(directSexr(fromOk('a×b')), '(* a b)');
      expect(directSexr(fromOk('a·b')), '(* a b)');
      expect(directSexr(fromOk('a÷b')), '(/ a b)');
      expect(directSexr(fromOk('a:b')), '(/ a b)');
      expect(directSexr(fromOk('a−b')), '(- a b)');
      expect(directSexr(fromOk('π')), 'pi');
      expect(directSexr(fromOk('1,5E3')), '1500');
      expect(directSexr(fromOk('1,5')), '3/2');
      expect(directSexr(fromOk('a≔5')), '(def a 5)');
      expect(directSexr(fromOk('a := 5')), '(def a 5)');
      expect(
        directSexr(fromOk('f(x) := x+1', userFunctions: {'f'})),
        '(defun f x (+ x 1))',
      );
      expect(directSexr(fromOk('log_b(2, x)')), '(log_base 2 x)');
      expect(directSexr(fromOk('nCr(5,2)')), '(nCr 5 2)');
    });

    test('errors are passed through', () {
      expect(fromErr('1+'), isA<IncompleteExpression>());
      expect(fromErr('sin()'), isA<IncompleteExpression>());
      expect(fromErr(''), isA<IncompleteExpression>());
      expect(fromErr('2+*3'), isA<MathError>());
    });
  });

  group('astToRow parenthesis rules', () {
    MathRow rowOf(String linear) => fromOk(linear);

    test('right nesting needs parentheses', () {
      // a−(b−c): associates wrongly on the right without parentheses.
      final r = rowOf('a-(b-c)');
      expect(r.nodes[2], isA<ParenNode>());
      expect(directSexr(r), '(- a (- b c))');
      final d = rowOf('a/(b/c)');
      expect(d.nodes.first, isA<FractionNode>());
      expect(directSexr(d), '(/ a (/ b c))');
    });

    test('implicit multiplication with a number on the right', () {
      final r = rowOf('2(3)');
      expect(r.nodes[1], isA<ParenNode>());
      expect(directSexr(r), '(*i 2 3)');
      expect(directSexr(rowOf('2x')), '(*i 2 x)');
      expect(directSexr(rowOf('xy')), '(*i x y)');
    });

    test('unary and postfix', () {
      expect(directSexr(rowOf('-(a+b)')), '(neg (+ a b))');
      expect(directSexr(rowOf('-2x')), '(neg (*i 2 x))');
      expect(directSexr(rowOf('(-a)!')), '(! (neg a))');
      expect(directSexr(rowOf('a!^2')), '(^ (! a) 2)');
    });

    test('percent nesting stays stable', () {
      // The hard case: the percent value is itself a percent form.
      final r = rowOf('a+(b+c%)%');
      expect(directSexr(r), '(percentOf + a (percentOf + b c))');
      expect(directSexr(rowOf('a+b%')), '(percentOf + a b)');
      expect(directSexr(rowOf('a+(b*c)%')), '(percentOf + a (* b c))');
      // Linear ^ binds into the percent value (parser behavior).
      expect(directSexr(rowOf('a+b^2%')), '(+ a (^ b (% 2)))');
      // Structural power as a percent value (only via editor/hand-built):
      // no parentheses needed because % stays outside.
      final pctPow = PercentOf(
        BinaryOp.add,
        VarRef('a'),
        Binary(BinaryOp.pow, VarRef('b'), NumberLit(RationalValue.fromInt(2))),
      );
      expect(directSexr(rowOfAst(pctPow)), '(percentOf + a (^ b 2))');
    });

    test('powers and roots', () {
      expect(directSexr(rowOf('(a+b)^2')), '(^ (+ a b) 2)');
      expect(directSexr(rowOf('x^(2^3)')), '(^ x (^ 2 3))');
      expect(directSexr(rowOf('(-a)^2')), '(^ (neg a) 2)');
      expect(directSexr(rowOf('2^-1')), '(^ 2 (neg 1))');
      expect(directSexr(rowOf('root(3,x)')), '(root 3 x)');
    });

    test('calls and chips', () {
      expect(directSexr(rowOf('sin(x)')), '(sin x)');
      expect(directSexr(rowOf('min(1,2)')), '(min 1 2)');
      final chipRow = rowOfAst(ValueLit(RealValue(0.5)));
      expect(chipRow.nodes.first, isA<ValueChipNode>());
    });

    test('numbers and special cases', () {
      expect(directSexr(rowOf('0.5')), '1/2');
      expect(directSexr(rowOf('12')), '12');
      expect(directSexr(rowOf('a := 5')), '(def a 5)');
      // Hand-built: a non-terminating literal becomes a fraction.
      final third = rowOfAst(
        NumberLit(RationalValue(BigInt.one, BigInt.from(3))),
      );
      expect(third.nodes.first, isA<FractionNode>());
      expect(directSexr(third), '(/ 1 3)');
    });
  });

  group('a variable named like a function', () {
    // f·(x+1) as a row: the letter `f`, then a parenthesis.
    final product = MathRow([
      const CharNode('f'),
      ParenNode(content: chars('x+1')),
    ]);

    test('is parenthesized where the text would read as a call', () {
      expect(lin(product), 'f(x+1)');
      expect(
        toLinear(product, userFunctions: {'f'}),
        const Ok<String, MathError>('(f)(x+1)'),
      );
      expect(
        directSexr(fromOk('(f)(x+1)', userFunctions: {'f'})),
        directSexr(product),
      );
    });

    test('also before a parenthesis that is only added for the text', () {
      // g·f·(a/b): the fraction is parenthesized, then `f`, then `g`.
      final row = MathRow([
        const CharNode('g'),
        const CharNode('f'),
        FractionNode(numerator: chars('a'), denominator: chars('b')),
      ]);
      expect(
        toLinear(row, userFunctions: {'f', 'g'}),
        const Ok<String, MathError>('(g) (f)( a/b)'),
      );
      expect(
        toLinear(row, userFunctions: {'g'}),
        const Ok<String, MathError>('g f( a/b)'),
      );
    });

    test('a real call stays a call', () {
      final call = MathRow([
        FuncNode(function: const UserFunctionRef('f'), args: [chars('x+1')]),
      ]);
      expect(
        toLinear(call, userFunctions: {'f'}),
        const Ok<String, MathError>('f(x+1)'),
      );
    });
  });

  group('percent in parentheses', () {
    test('stays in parentheses in both directions', () {
      expect(lin(fromOk('100+(10%)')), '100+(10%)');
      expect(lin(fromOk('100+10%')), '100+10%');
      expect(directSexr(fromOk('100+(10%)')), '(+ 100 (% 10))');
      expect(directSexr(fromOk('100-(10%)')), '(- 100 (% 10))');
      expect(directSexr(fromOk('100+10%')), '(percentOf + 100 10)');
    });

    test('a hand-built sum with a percentage is parenthesized', () {
      final hundred = NumberLit(RationalValue.fromInt(100));
      final ten = NumberLit(RationalValue.fromInt(10));
      final sum = Binary(
        BinaryOp.add,
        hundred,
        Postfix(PostfixOp.percent, ten),
      );
      expect(directSexr(rowOfAst(sum)), '(+ 100 (% 10))');
    });
  });

  group('binding regressions', () {
    test('implicit multiplication: digits do not merge', () {
      // implicit(5, %(8)) → [5, (8%)], not [5, 8, %] (= %(58)).
      final tokens = tokenizeRow(fromOk('5(8%)')) as Ok<List<Token>, MathError>;
      final parsed = Parser.parse(tokens.value) as Ok<Statement, MathError>;
      final ast = parsed.value;
      final row = rowOfStatement(ast);
      expect(lin(row), '5(8%)');
      expect(directSexr(row), toSExpr(ast));
    });

    test('star form after an implicit context: the mantissa protects', () {
      // [y, 7, SciExp[x]] → `y(7*10^(x))`, otherwise `y7` would bind first.
      final row = MathRow([
        ...chars('y7').nodes,
        SciExpNode(exponent: chars('x')),
      ]);
      expect(lin(row), 'y(7*10^(x))');
      expect(directSexr(fromOk(lin(row))), directSexr(row));
    });

    test('double × does not fold into a power', () {
      // [a, ×, ×, 4] → `a* *4` (error on both sides), not `a**4` (= a^4).
      final row = chars('a××4');
      expect(lin(row), 'a* *4');
      expect(directSexr(row), isA<MathError>());
    });

    test('function after a letter does not merge', () {
      // [a, sin(x)] → `a sin(x)`, not `asin(x)`.
      final row = MathRow([...chars('a').nodes, ...fromOk('sin(x)').nodes]);
      expect(lin(row), 'a sin(x)');
      expect(directSexr(fromOk(lin(row))), directSexr(row));
    });

    Statement stmtOf(String linear) {
      final tokens = tokenizeRow(fromOk(linear)) as Ok<List<Token>, MathError>;
      return (Parser.parse(tokens.value) as Ok<Statement, MathError>).value;
    }

    test('postfix binds over a power, not over percent', () {
      // (x^2)% needs parentheses (`x^2%` would be `x^(2%)`); (a+b%)! as well.
      final powRow = rowOfStatement(stmtOf('(x^2)%'));
      expect(lin(powRow), '(x^2)%');
      expect(directSexr(powRow), directSexr(fromOk('(x^2)%')));
      final pctRow = rowOfStatement(stmtOf('(a+b%)!'));
      expect(lin(pctRow), '(a+b%)!');
      expect(directSexr(pctRow), directSexr(fromOk('(a+b%)!')));
    });

    test('explicit times with a group on the right parenthesizes', () {
      // a*(b+c) → [a, ×, (b+c)].
      final row = rowOfStatement(stmtOf('a*(b+c)'));
      expect(lin(row), 'a*(b+c)');
      expect(directSexr(row), directSexr(fromOk('a*(b+c)')));
    });

    test('fraction chip in the denominator: no `6/1/3`', () {
      final row = MathRow([
        CharNode('6'),
        CharNode('÷'),
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ]);
      expect(lin(row), '6/(1/3)');
      expect(directSexr(fromOk(lin(row))), '(/ 6 (/ 1 3))');
    });

    test('chip 0 before b/o/x does not become a base prefix', () {
      final row = MathRow([
        ValueChipNode(value: RationalValue.fromInt(0)),
        CharNode('b'),
        CharNode('1'),
      ]);
      expect(lin(row), '(0)b1');
      expect(directSexr(fromOk(lin(row))), '(*i (*i 0 b) 1)');
    });

    test('postfix before a power and implicit continuation', () {
      final row = MathRow([
        CharNode('3'),
        const SymbolNode(SymbolKind.factorial),
        SupNode(exponent: chars('2')),
        CharNode('x'),
      ]);
      expect(lin(row), '(3!^2)x');
      expect(directSexr(row), '(*i (^ (! 3) 2) x)');
      expect(directSexr(fromOk(lin(row))), directSexr(row));
    });

    test('power of ten after a parenthesized digit sequence', () {
      final chip = ValueChipNode(value: RationalValue.fromInt(6));
      final row = MathRow([
        chip,
        CharNode('1'),
        SciExpNode(exponent: chars('6')),
      ]);
      expect(lin(row), '6(1E6)');
      expect(directSexr(fromOk(lin(row))), '(*i 6 1000000)');
      final star = MathRow([
        chip,
        CharNode('1'),
        SciExpNode(exponent: chars('x')),
      ]);
      expect(lin(star), '6(1*10^(x))');
      expect(directSexr(fromOk(lin(star))), '(*i 6 (* 1 (^ 10 x)))');
    });

    test('E sign in the exponent does not parenthesize', () {
      // [2, ^[5, ×10^[−3]]] → `2^5E-3` (the E minus is not binary).
      final row = MathRow([
        ...chars('2').nodes,
        SupNode(
          exponent: MathRow([
            ...chars('5').nodes,
            SciExpNode(exponent: chars('−3')),
          ]),
        ),
      ]);
      expect(lin(row), '2^5E-3');
      expect(directSexr(fromOk(lin(row))), directSexr(row));
    });
  });
}
