import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// M4: input pipeline: parse + resolve + evaluate (concept 10.2).
void main() {
  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  MathRow rowOf(String linear) {
    final parsed = fromLinear(linear);
    expect(parsed, isA<Ok<MathRow, MathError>>(), reason: '$parsed');
    return (parsed as Ok<MathRow, MathError>).value;
  }

  InputEvaluation run(
    MathRow row, {
    Environment? env,
    Value? ans,
    AngleMode angleMode = AngleMode.deg,
  }) => evaluateEditorInput(
    row: row,
    env: env ?? Environment.empty,
    ans: ans ?? RationalValue.fromInt(0),
    angleMode: angleMode,
  );

  group('calculations', () {
    test('empty input', () {
      final eval = run(MathRow([]));
      expect(eval.empty, isTrue);
      expect(eval.ok, isFalse);
    });

    test('single value: evaluated but flagged', () {
      final eval = run(chars('42'));
      expect(eval.singleValue, isTrue);
      expect(eval.value, RationalValue.fromInt(42));
      expect(eval.error, isNull);
      final chip = run(
        MathRow([ValueChipNode(value: RationalValue.fromInt(7))]),
      );
      expect(chip.singleValue, isTrue);
      expect(chip.value, RationalValue.fromInt(7));
    });

    test('basic arithmetic', () {
      expect(run(rowOf('12×4,5')).value, RationalValue.fromInt(54));
      expect(run(rowOf('1+2×3')).value, RationalValue.fromInt(7));
    });

    test('angle mode', () {
      final deg = run(rowOf('sin(30)'), angleMode: AngleMode.deg);
      expect(deg.value, RationalValue(BigInt.one, BigInt.two));
      final rad = run(rowOf('sin(30)'), angleMode: AngleMode.rad);
      expect(rad.value, isA<RealValue>());
    });

    test('variables and ans', () {
      final env = Environment(variables: {'a': RationalValue.fromInt(5)});
      expect(run(rowOf('a×2'), env: env).value, RationalValue.fromInt(10));
      expect(
        run(rowOf('ans+1'), ans: RationalValue.fromInt(41)).value,
        RationalValue.fromInt(42),
      );
    });

    test('a function of x is not evaluated', () {
      final eval = run(rowOf('x^2−2'));
      expect(eval.error, isNull);
      expect(eval.value, isNull);
      expect(eval.resolved?.isFunctionOfX, isTrue);
    });
  });

  group('definitions', () {
    test('variable: name checked, body evaluated', () {
      final eval = run(rowOf('a:=5'));
      expect(eval.error, isNull);
      expect(eval.value, RationalValue.fromInt(5));
      expect(eval.statement, isA<VarDefinition>());
    });

    test('reserved definition name', () {
      final eval = run(rowOf('x:=3'));
      expect(eval.error, isA<ReservedName>());
    });

    test('free x in a variable body', () {
      final eval = run(rowOf('a:=x+1'));
      expect(eval.error, isA<InvalidDefinition>());
      expect((eval.error as InvalidDefinition).reason, 'body');
    });

    test('unknown name in a variable body', () {
      final eval = run(rowOf('a:=b+1'));
      expect(eval.error, isA<UnknownName>());
    });

    test('function: body stays raw (late binding)', () {
      // `a` is undefined, still no error.
      final eval = run(rowOf('f(x):=a×x'));
      expect(eval.error, isNull);
      expect(eval.value, isNull);
      expect(eval.statement, isA<FuncDefinition>());
    });

    test('reserved name in a function body', () {
      final eval = run(rowOf('f(x):=t+1'));
      expect(eval.error, isA<InvalidDefinition>());
      expect((eval.error as InvalidDefinition).reason, 'body');
    });

    test('reserved call and root index in the body', () {
      MathRow defWith(MathRow body) => MathRow([
        FuncNode(function: const UserFunctionRef('f'), args: [chars('x')]),
        const SymbolNode(SymbolKind.assign),
        ...body.nodes,
      ]);
      // Call of `user:e` (reserved).
      final callEval = run(
        defWith(
          MathRow([
            FuncNode(function: const UserFunctionRef('e'), args: [chars('x')]),
          ]),
        ),
      );
      expect(callEval.error, isA<InvalidDefinition>());
      // Reserved root index.
      final rootEval = run(
        defWith(MathRow([RootNode(index: chars('t'), radicand: chars('x'))])),
      );
      expect(rootEval.error, isA<InvalidDefinition>());
      // Clean calls stay valid.
      expect(run(rowOf('f(x):=sin(x)+1')).error, isNull);
      final builtinArg = run(rowOf('f(x):=sin(t)'));
      expect(builtinArg.error, isA<InvalidDefinition>());
    });

    test('clean structure bodies stay valid', () {
      expect(run(rowOf('f(x):=-x')).error, isNull);
      expect(run(rowOf('f(x):=x!+1')).error, isNull);
      expect(run(rowOf('f(x):=x+50%')).error, isNull);
      expect(run(rowOf('f(x):=sqrt(x)')).error, isNull);
    });

    test('reserved function name is rejected', () {
      final head = MathRow([
        FuncNode(function: const UserFunctionRef('e'), args: [chars('x')]),
        const SymbolNode(SymbolKind.assign),
        ...chars('x+1').nodes,
      ]);
      final eval = run(head);
      expect(eval.error, isA<ReservedName>());
    });
  });

  group('errors', () {
    test('tokenize error (second separator, hand-built)', () {
      final eval = run(chars('1,,'));
      expect(eval.error, isA<UnexpectedToken>());
    });

    test('incomplete, division by zero, overflow', () {
      // Incomplete input, hand-built (`fromLinear` parses strictly).
      expect(run(chars('1+')).error, isA<MathError>());
      expect(run(rowOf('1÷0')).error, isA<DivisionByZero>());
      // `10^1000` can be represented exactly; `1001!` overflows (M1 rule).
      expect(run(rowOf('1001!')).error, isA<OverflowError>());
    });

    test('unknown name with a path', () {
      final eval = run(rowOf('a+1'));
      final error = eval.error;
      expect(error, isA<UnknownName>());
      expect((error as UnknownName).name, 'a');
      expect(error.at, isNotNull);
    });
  });
}
