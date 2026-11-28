import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

void main() {
  Value evalIn(
    String linear, {
    AngleMode mode = AngleMode.deg,
    Environment? env,
  }) {
    final e = env ?? Environment.empty;
    final tokens =
        (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
    final stmt = (Parser.parse(
      tokens,
      userFunctions: e.functions.keys.toSet(),
    ) as Ok<Statement, MathError>).value;
    final resolved =
        (Resolver.resolve(stmt, e) as Ok<ResolvedStatement, MathError>).value;
    final expr = (resolved.statement as ExprStatement).expr;
    return (Evaluator.evaluate(
      expr,
      EvalContext(angleMode: mode, env: e),
    ) as Ok<Value, MathError>).value;
  }

  group('DEG trigonometry', () {
    test('exact table values', () {
      expectDisplay('sin(30)', '= 0,5');
      expectDisplay('sin(150)', '= 0,5');
      expectDisplay('sin(90)', '= 1');
      expectDisplay('sin(270)', '= −1');
      expectDisplay('sin(180)', '= 0');
      expectDisplay('cos(60)', '= 0,5');
      expectDisplay('cos(180)', '= −1');
      expectDisplay('tan(45)', '= 1');
      expectDisplay('tan(135)', '= −1');
      expectDisplay('tan(0)', '= 0');
    });

    test('negative and large angles', () {
      expectDisplay('sin(-30)', '= −0,5');
      expectDisplay('sin(390)', '= 0,5');
      expectDisplay('cos(-180)', '= −1');
    });

    test('non-exact values approximated', () {
      expectDisplay('sin(45)', '≈ 0,707106781187');
      expectDisplay('sin(15)', '≈ 0,258819045103');
      expectDisplay('cos(45)', '≈ 0,707106781187');
    });

    test('poles', () {
      expectMathError<UndefinedError>('tan(90)');
      expectMathError<UndefinedError>('tan(270)');
      expectMathError<UndefinedError>('tan(-90)');
    });
  });

  group('RAD trigonometry', () {
    test('snap to 0', () {
      expectDisplay('sin(pi)', '= 0', mode: AngleMode.rad);
      expectDisplay('cos(pi/2)', '= 0', mode: AngleMode.rad);
    });

    test('an exact 0 gives exact values', () {
      expectDisplay('sin(0)', '= 0', mode: AngleMode.rad);
      expectDisplay('tan(0)', '= 0', mode: AngleMode.rad);
      expectDisplay('cos(0)', '= 1', mode: AngleMode.rad);
      expectDisplay('cos(0)', '= 1');
      // An approximate 0 keeps the approximate result.
      expectDisplay('cos(pi-pi)', '≈ 1', mode: AngleMode.rad);
      expectDisplay('cos(pi)', '≈ −1', mode: AngleMode.rad);
    });

    test('pole', () {
      final r = evaluateLinear('tan(pi/2)', mode: AngleMode.rad);
      expect(
        (r as Err<FormattedNumber, MathError>).error,
        isA<UndefinedError>(),
      );
    });

    test('normal values', () {
      final v = evalIn('sin(1)', mode: AngleMode.rad) as RealValue;
      expect(v.v, closeTo(math.sin(1), 1e-15));
    });

    test('huge exact argument → overflow instead of NaN', () {
      for (final s in ['sin(1e400)', 'cos(1e400)', 'tan(1e400)']) {
        final r = evaluateLinear(s, mode: AngleMode.rad);
        expect(
          (r as Err<FormattedNumber, MathError>).error,
          isA<OverflowError>(),
          reason: s,
        );
      }
    });
  });

  group('inverses', () {
    test('DEG: exact arguments with an exact angle', () {
      const exact = {
        'asin(-1)': '= −90',
        'asin(-1/2)': '= −30',
        'asin(0)': '= 0',
        'asin(0.5)': '= 30',
        'asin(1)': '= 90',
        'acos(-1)': '= 180',
        'acos(-0.5)': '= 120',
        'acos(0)': '= 90',
        'acos(1/2)': '= 60',
        'acos(1)': '= 0',
        'atan(-1)': '= −45',
        'atan(0)': '= 0',
        'atan(1)': '= 45',
      };
      exact.forEach(expectDisplay);
    });

    test('DEG: a result next to a round angle stays approximate', () {
      // Exact arguments that are not in the table.
      expectDisplay('atan(1.00000000000001)', '≈ 45');
      expectDisplay('asin(0.50000000000001)', '≈ 30');
      expectDisplay('acos(0.5000000000001)', '≈ 60');
      expectDisplay('atan(1e14)', '≈ 90');
      expectDisplay('acos(1e-14)', '≈ 90');
      expect(evalIn('atan(1.00000000000001)').toDouble, greaterThan(45));
      // Approximate arguments: the angle is rounded, not exact.
      expectDisplay('asin(sqrt(3)/2)', '≈ 60');
      expectDisplay('atan(sqrt(3))', '≈ 60');
      expect(evalIn('asin(sqrt(3)/2)'), RealValue(60));
      expectDisplay('asin(pi-pi)', '≈ 0');
      expectDisplay('acos(pi/pi)', '≈ 0');
    });

    test('RAD: only the angle 0 is exact', () {
      const rad = AngleMode.rad;
      expectDisplay('asin(0)', '= 0', mode: rad);
      expectDisplay('atan(0)', '= 0', mode: rad);
      expectDisplay('acos(1)', '= 0', mode: rad);
      expectDisplay('asin(1/2)', '≈ 0,523598775598', mode: rad);
      expectDisplay('asin(1)', '≈ 1,57079632679', mode: rad);
      expectDisplay('acos(0)', '≈ 1,57079632679', mode: rad);
      expectDisplay('atan(1)', '≈ 0,785398163397', mode: rad);
      expectDisplay('acos(pi/pi)', '≈ 0', mode: rad);
    });

    test('domains', () {
      expectMathError<DomainError>('asin(2)');
      expectMathError<DomainError>('acos(-2)');
    });

    test('exact zeros', () {
      expectDisplay('asin(0)', '= 0');
      expectDisplay('atan(0)', '= 0');
      expectDisplay('acos(1)', '= 0');
    });
  });

  group('hyperbolic', () {
    test('exact special values', () {
      expectDisplay('sinh(0)', '= 0');
      expectDisplay('cosh(0)', '= 1');
      expectDisplay('tanh(0)', '= 0');
      expectDisplay('asinh(0)', '= 0');
      expectDisplay('acosh(1)', '= 0');
      expectDisplay('atanh(0)', '= 0');
    });

    test('values and ranges', () {
      final v = evalIn('sinh(1)') as RealValue;
      expect(v.v, closeTo((math.e - 1 / math.e) / 2, 1e-15));
      expectMathError<DomainError>('acosh(0)');
      expectMathError<DomainError>('atanh(1)');
      expectMathError<DomainError>('atanh(-2)');
    });
  });

  group('logarithms', () {
    test('exact special values', () {
      expectDisplay('ln(1)', '= 0');
      expectDisplay('log(1)', '= 0');
      expectDisplay('log(10)', '= 1');
      expectDisplay('log(100)', '= 2');
      expectDisplay('log(0.01)', '= −2');
      expectDisplay('log_b(2,8)', '= 3');
      expectDisplay('log_b(2,1/8)', '= −3');
      expectDisplay('log_b(10,10)', '= 1');
    });

    test('ranges', () {
      expectMathError<DomainError>('ln(0)');
      expectMathError<DomainError>('ln(-1)');
      expectMathError<DomainError>('log_b(1,5)');
      expectMathError<DomainError>('log_b(-2,5)');
      expectMathError<DomainError>('log_b(2,0)');
    });

    test('values', () {
      final v = evalIn('ln(e)') as RealValue;
      expect(v.v, closeTo(1, 1e-15));
    });

    test('exact arguments outside the double range', () {
      expect(
        (evalIn('ln(1e400)') as RealValue).v,
        closeTo(921.0340371976183, 1e-9),
      );
      expect(
        (evalIn('ln(1e-400)') as RealValue).v,
        closeTo(-921.0340371976183, 1e-9),
      );
      expect(
        (evalIn('log(3*1e400)') as RealValue).v,
        closeTo(400.47712125471966, 1e-9),
      );
      expect(
        (evalIn('log(1e-400/3)') as RealValue).v,
        closeTo(-400.47712125471966, 1e-9),
      );
      expect(
        (evalIn('log_b(2,3*1e400)') as RealValue).v,
        closeTo(1330.3562004556, 1e-6),
      );
      expectMathError<DomainError>('ln(-1e400)');
    });
  });

  group('more builtins', () {
    test('absolute value, floor, min/max', () {
      expectDisplay('abs(-3)', '= 3');
      expectDisplay('floor(7/2)', '= 3');
      expectDisplay('ceil(7/2)', '= 4');
      expectDisplay('round(5/2)', '= 3');
      expectDisplay('min(3,7)', '= 3');
      expectDisplay('max(3,7)', '= 7');
      expectDisplay('mod(7,3)', '= 1');
      expectDisplay('gcd(12,18)', '= 6');
      expectDisplay('lcm(4,6)', '= 12');
      expectDisplay('nPr(5,2)', '= 20');
    });

    test('edge cases min/max, mod, round, gcd, powers', () {
      expectDisplay('max(1/2,pi-pi+1/2)', '= 0,5');
      expectDisplay('min(pi-pi+1/2,1/2)', '= 0,5');
      final m = evalIn('mod(pi,-3)') as RealValue;
      expect(m.v, closeTo(math.pi - 6, 1e-15));
      expectDisplay('round(0.49999999999999994*pi/pi)', '≈ 0');
      expectDisplay('gcd(2^31,4)', '= 4');
      expectDisplay('lcm(2^31,3)', '= 6 442 450 944');
      expectDisplay('1^2000', '= 1');
      expectDisplay('(-1)^2001', '= −1');
      expectMathError<OverflowError>('nCr(1000000,100000)');
    });

    test('huge literal exponents immediately', () {
      final sw = Stopwatch()..start();
      expectMathError<OverflowError>('1e999999');
      expectDisplay('1e-999999', '≈ 0');
      expectMathError<OverflowError>('1e9999999');
      expect(sw.elapsedMilliseconds, lessThan(500));
    });

    test('rand in [0,1)', () {
      for (var i = 0; i < 20; i++) {
        final v = evalIn('rand()') as RealValue;
        expect(v.v, greaterThanOrEqualTo(0));
        expect(v.v, lessThan(1));
      }
      final bare = evalIn('rand');
      expect(bare, isA<RealValue>());
    });
  });

  group('degree postfix', () {
    test('DEG: identity', () {
      expectDisplay('30°', '= 30');
    });

    test('RAD: radians', () {
      final v = evalIn('30°', mode: AngleMode.rad) as RealValue;
      expect(v.v, closeTo(math.pi / 6, 1e-15));
    });
  });

  group('powers of a base near 1', () {
    test('(1 + 1/n)^n approaches e with all displayed digits', () {
      expectDisplay('(1+1e-6)^(1e6)', '≈ 2,71828046932');
      expectDisplay('(1+1e-8)^(1e8)', '≈ 2,71828181487');
      expectDisplay('(1+1e-10)^(1e10)', '≈ 2,71828182832');
      expectDisplay('(1+1e-15)^(1e15)', '≈ 2,71828182846');
      expectDisplay('(1+1/1e15)^1e15', '≈ 2,71828182846');
      expectDisplay('(1+1e-16)^(1e16)', '≈ 2,71828182846');
      expectDisplay('(1-1e-15)^(1e15)', '≈ 0,367879441171');
      expectDisplay('1,0000000001^1e12', '≈ 2,688117128×10⁴³');
    });

    test('agrees with the logarithm route', () {
      for (final n in ['1e6', '1e9', '1e12']) {
        final direct = evalIn('(1+1/$n)^$n').toDouble;
        final viaLog = evalIn('e^($n*ln(1+1/$n))').toDouble;
        expect(direct, closeTo(viaLog, 1e-14), reason: n);
      }
    });

    test('exact results and small exponents are unchanged', () {
      expectDisplay('1,5^2', '= 2,25');
      expectDisplay('1,21^(1/2)', '= 1,1');
      expectDisplay('(1+1/240)^360', '≈ 4,46774431401');
      expectDisplay('1,5^(1/3)', '≈ 1,14471424255');
    });
  });

  group('roots', () {
    test('forms', () {
      expectDisplay('sqrt(16)', '= 4');
      expectDisplay('root(3,27)', '= 3');
      expectDisplay('root(3,-8)', '= −2');
      // Odd root of a negative non-power (like the compiler).
      expect(
        (evalIn('root(3,-9)') as RealValue).v,
        closeTo(-2.080083823051904, 1e-15),
      );
      expect(
        (evalIn('(-9)^(1/3)') as RealValue).v,
        closeTo(-2.080083823051904, 1e-15),
      );
      expectDisplay('√16', '= 4');
      expectDisplay('|−5|', '= 5');
    });

    test('errors', () {
      expectMathError<DomainError>('sqrt(-1)');
      expectMathError<InvalidArgument>('root(0,5)');
      expectMathError<InvalidArgument>('root(2.5,5)');
    });
  });

  group('variables and functions', () {
    Expr parseExprOf(String linear) {
      final tokens =
          (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
      final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
      return (stmt as ExprStatement).expr;
    }

    Environment envWithAB() => Environment(
      variables: {'a': RationalValue.fromInt(5)},
      functions: {
        'f': ResolvedFunction(
          name: 'f',
          param: 'x',
          body: parseExprOf('x^2+1'),
        ),
      },
    );

    test('reading a variable', () {
      final r = evaluateLinear('a*2', env: envWithAB());
      expect(
        (r as Ok<FormattedNumber, MathError>).value.toDisplayString(
          separator: ',',
        ),
        '= 10',
      );
    });

    test('unknown variable', () {
      final r = evaluateLinear('b+1');
      final err = (r as Err<FormattedNumber, MathError>).error;
      expect(err, isA<UnknownName>());
      expect((err as UnknownName).name, 'b');
    });

    test('function without a call', () {
      final r = evaluateLinear('f+1', env: envWithAB());
      expect(
        (r as Err<FormattedNumber, MathError>).error,
        isA<FunctionWithoutCall>(),
      );
    });

    test('function call', () {
      final r = evaluateLinear('f(2)', env: envWithAB());
      expect(
        (r as Ok<FormattedNumber, MathError>).value.toDisplayString(
          separator: ',',
        ),
        '= 5',
      );
    });

    test('ans', () {
      final r = evaluateLinear('ans+1', ans: RationalValue.fromInt(41));
      expect(
        (r as Ok<FormattedNumber, MathError>).value.toDisplayString(
          separator: ',',
        ),
        '= 42',
      );
      final fresh = evaluateLinear('ans');
      expect(
        (fresh as Ok<FormattedNumber, MathError>).value.toDisplayString(
          separator: ',',
        ),
        '= 0',
      );
    });
  });

  group('definitions', () {
    test('variable definition parses and resolves', () {
      final tokens =
          (LinearLexer.tokenize('a := 5') as Ok<List<Token>, MathError>).value;
      final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
      expect(stmt, isA<VarDefinition>());
      final resolved = (Resolver.resolve(
        stmt,
        Environment.empty,
      ) as Ok<ResolvedStatement, MathError>).value;
      expect(resolved.statement, isA<VarDefinition>());
    });

    test('reserved names', () {
      for (final name in ['x', 'e', 't', 'i']) {
        final tokens = (LinearLexer.tokenize(
          '$name := 5',
        ) as Ok<List<Token>, MathError>).value;
        final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
        final r = Resolver.resolve(stmt, Environment.empty);
        expect(
          (r as Err<ResolvedStatement, MathError>).error,
          isA<ReservedName>(),
          reason: name,
        );
      }
    });

    test('function definition', () {
      final tokens = (LinearLexer.tokenize(
        'f(x) := x^2',
      ) as Ok<List<Token>, MathError>).value;
      final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
      expect(stmt, isA<FuncDefinition>());
      expect(toSExpr(stmt), '(defun f x (^ x 2))');
    });

    test('wrong parameter', () {
      final tokens = (LinearLexer.tokenize(
        'f(y) := y',
      ) as Ok<List<Token>, MathError>).value;
      final r = Parser.parse(tokens);
      expect((r as Err<Statement, MathError>).error, isA<InvalidDefinition>());
    });
  });

  group('parser errors', () {
    test('cases', () {
      expectMathError<IncompleteExpression>('1+');
      expectMathError<IncompleteExpression>('sin(');
      expectMathError<IncompleteExpression>('');
      expectMathError<UnexpectedToken>('1 2');
      expectMathError<UnexpectedToken>('1)');
      expectMathError<UnexpectedToken>('sin 2');
      expectMathError<InvalidArgument>('sin(1;2)');
      expectMathError<InvalidArgument>('nCr(5)');
      // Comma heuristic: 1-argument function → decimal comma.
      expectDisplay('sin(1,2)', '≈ 0,0209424198834');
      expectMathError<IncompleteExpression>('nCr(5,)');
      expectMathError<UnexpectedToken>('a ≔ b ≔ 3');
    });

    test('recursion depth', () {
      final deep = '${'(' * 300}1${')' * 300}';
      expectMathError<RecursionTooDeep>(deep);
    });
  });

  group('base literals', () {
    test('compute with and mix bases', () {
      expectDisplay('0xFF+1', '= 256');
      expectDisplay('0b101*0o10', '= 40');
      expectDisplay('0xff-255', '= 0');
      expectDisplay('-0x10', '= −16');
    });
  });

  group('integer division', () {
    test('div matches mod', () {
      expectDisplay('div(7, 2)', '= 3');
      expectDisplay('div(-7, 2)', '= −4');
      expectDisplay('div(7, -2)', '= −4');
      expectDisplay('div(0xFF, 0x10)', '= 15');
      expectDisplay('div(7,5; 2)', '= 3');
      expectMathError<DivisionByZero>('div(1, 0)');
    });

    test('the compiler computes the same', () {
      final env = Environment.empty;
      double run(String linear) {
        final tokens =
            (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
        final stmt = (Parser.parse(tokens) as Ok<Statement, MathError>).value;
        final resolved = (Resolver.resolve(
          stmt,
          env,
        ) as Ok<ResolvedStatement, MathError>).value;
        final fn = Compiler.compile(
          (resolved.statement as ExprStatement).expr,
          env,
          AngleMode.rad,
        );
        return fn(0);
      }

      expect(run('div(-7, 2)'), -4);
      expect(run('div(1, 0)').isNaN, isTrue);
    });

    test('DEG trig on approximate arguments has no rounding noise', () {
      expectDisplay('sin(180/pi*pi)', '≈ 0');
      expectDisplay('cos(90*pi/pi)', '≈ 0');
      expectDisplay('tan(180/pi*pi)', '≈ 0');
      expectDisplay('sin(30*pi/pi)', '≈ 0,5');
    });

    test('logarithm to a base near 1 stays within the preview budget', () {
      final watch = Stopwatch()..start();
      expect(
        evalIn('log_b(1.001,2)').toDouble,
        closeTo(693.4936964168973, 1e-8),
      );
      expect(evalIn('log_b(1.0025,10)').toDouble, closeTo(922.184850638, 1e-6));
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('exact integer logarithms have no iteration cap', () {
      expectDisplay('log_b(2,2^1000*2^24)', '= 1024');
      expectDisplay('log_b(2,8)', '= 3');
      expectDisplay('log_b(1/2,8)', '= −3');
      expectDisplay('log_b(2/3,9/4)', '= −2');
      expectDisplay('log_b(4,8)', '≈ 1,5');
      expectDisplay('log(1e-400)', '= −400');
    });

    test('long flat chains are not deep nesting', () {
      expectDisplay(List.filled(258, '1').join('+'), '= 258');
      expectDisplay(List.filled(5000, '1').join('+'), '= 5000');
      expectDisplay('1${'-1' * 400}', '= −399');
      expectDisplay('1${'*1' * 400}', '= 1');
      expectDisplay('1${'!' * 300}', '= 1');
      expect(
        Evaluator.evaluate(
          sumChain(NumberLit(RationalValue.fromInt(1)), 29999),
          EvalContext(angleMode: AngleMode.deg),
        ),
        Ok<Value, MathError>(RationalValue.fromInt(30000)),
      );
    });

    test('real nesting is still bounded', () {
      expectMathError<RecursionTooDeep>('${'(' * 300}1${')' * 300}');
      expectMathError<RecursionTooDeep>('1${'!' * 5000}');
    });

    test('DEG: large exact angles are reduced mod 360 exactly', () {
      expectDisplay('sin(10^20+1)', '≈ −0,981627183448'); // sin 281°
      expectDisplay('sin(281)', '≈ −0,981627183448');
      expectDisplay('cos(10^18+1)', '≈ 0,190808995377'); // cos 281°
      expectDisplay('tan(10^17+1)', '≈ −5,14455401597'); // tan 281°
      expectDisplay('sin(36000000031)', '≈ 0,51503807491');
      expectDisplay('sin(31)', '≈ 0,51503807491');
    });

    test('RAD snap is relative to the argument, never for tiny arguments', () {
      const rad = AngleMode.rad;
      expectDisplay('sin(1e-16)', '≈ 1×10⁻¹⁶', mode: rad);
      expectDisplay('1/sin(1e-16)', '≈ 1×10¹⁶', mode: rad);
      expectDisplay('sin(1e-400)', '≈ 0', mode: rad);
      expectDisplay('sin(0)', '= 0', mode: rad);
      expectDisplay('sin(pi)', '= 0', mode: rad);
      expectDisplay('sin(100*pi)', '= 0', mode: rad);
      expectDisplay('cos(pi/2)', '= 0', mode: rad);
      expectDisplay('cos(1001*pi/2)', '= 0', mode: rad);
      expectMathError<UndefinedError>('tan(90)');
      expect(
        evaluateLinear('tan(201*pi/2)', mode: rad),
        isA<Err<FormattedNumber, MathError>>(),
      );
      // A genuinely small result at a larger argument is kept.
      expect(
        evalIn('sin(3.141592653589)', mode: rad).toDouble,
        closeTo(7.932e-13, 1e-15),
      );
    });

    test('DEG inverse functions never snap to 0', () {
      expectDisplay('atan(1e-14)', '≈ 5,729577951×10⁻¹³');
      expectDisplay('asin(1e-15)', '≈ 5,729577951×10⁻¹⁴');
      expectDisplay('atan(0)', '= 0');
      expectDisplay('asin(0.5)', '= 30');
    });

    test('asin/acos tolerate rounding noise at the domain edge', () {
      expectDisplay('asin(sqrt(0.5)^2*2)', '≈ 90');
      expectDisplay('acos(sqrt(0.5)^2*2)', '≈ 0');
      expectDisplay('acos(-(sqrt(0.5)^2*2))', '≈ 180');
      expectMathError<DomainError>('asin(1.0000000001)');
      expectMathError<DomainError>('asin(1.00000001*pi/pi)');
      // Exact arguments are compared exactly.
      expectMathError<DomainError>('asin(1+1e-30)');
      expectMathError<DomainError>('acos(-1-1e-30)');
    });

    test('DEG tan: exact arguments are only undefined exactly at the pole', () {
      expect(
        evalIn('tan(90.00000000001)').toDouble / -5729577951308.232,
        closeTo(1, 1e-12),
      );
      expect(
        evalIn('tan(89.9999999999999)').toDouble / 572957795130823.2,
        closeTo(1, 1e-12),
      );
      expectMathError<UndefinedError>('tan(90)');
      expectMathError<UndefinedError>('tan(90*pi/pi)');
      expectMathError<OverflowError>('tan(90+1e-400)');
      // Next to a zero the result keeps its digits as well.
      expect(
        evalIn('sin(180.00000000001)').toDouble / -1.7453292519943295e-13,
        closeTo(1, 1e-12),
      );
    });

    test('a huge root index is an integer', () {
      expect(evalIn('root(2^30,2)').toDouble, closeTo(1, 1e-8));
      expectMathError<InvalidArgument>('root(2.5,4)');
      expectMathError<InvalidArgument>('root(0,4)');
      expectMathError<OverflowError>('(10^12)!');
    });

    test('logarithms of exact values near 1', () {
      expectDisplay('ln(1+1e-20)', '≈ 1×10⁻²⁰');
      expectDisplay('ln(1-1e-20)', '≈ −1×10⁻²⁰');
      expect(
        evalIn('ln(1+1e-10)').toDouble / 9.9999999995e-11,
        closeTo(1, 1e-14),
      );
      expect(
        evalIn('log(1+1e-20)').toDouble / 4.342944819032518e-21,
        closeTo(1, 1e-12),
      );
      expect(
        evalIn('log_b(1+1e-20,2)').toDouble / 6.931471805599453e19,
        closeTo(1, 1e-12),
      );
      expectDisplay('ln(1)', '= 0');
      expectDisplay('log(1)', '= 0');
      expectDisplay('log_b(2,1)', '= 0');
      expectMathError<DomainError>('log_b(1,5)');
      expectDisplay('ln(2)', '≈ 0,69314718056');
    });
  });

  group('hand-built expressions', () {
    test('recursion depth', () {
      Expr e = NumberLit(RationalValue.fromInt(1));
      for (var i = 0; i < 300; i++) {
        e = Unary(UnaryOp.neg, e);
      }
      final r = Evaluator.evaluate(e, EvalContext(angleMode: AngleMode.deg));
      expect((r as Err<Value, MathError>).error, isA<RecursionTooDeep>());
    });

    test('free x without a binding', () {
      final r = Evaluator.evaluate(
        const VarRef('x'),
        EvalContext(angleMode: AngleMode.deg),
      );
      expect((r as Err<Value, MathError>).error, isA<UnknownName>());
    });

    test('function without a call / unknown name', () {
      final env = Environment(
        functions: {
          'f': ResolvedFunction(
            name: 'f',
            param: 'x',
            body: NumberLit(RationalValue.fromInt(1)),
          ),
        },
      );
      final ctx = EvalContext(angleMode: AngleMode.deg, env: env);
      expect(
        (Evaluator.evaluate(
          const VarRef('f'),
          ctx,
        ) as Err<Value, MathError>).error,
        isA<FunctionWithoutCall>(),
      );
      expect(
        (Evaluator.evaluate(
          const VarRef('z'),
          ctx,
        ) as Err<Value, MathError>).error,
        isA<UnknownName>(),
      );
    });

    test('call errors directly', () {
      final ctx = EvalContext(angleMode: AngleMode.deg);
      final one = NumberLit(RationalValue.fromInt(1));
      expect(
        (Evaluator.evaluate(
          Call(const UserFunctionRef('z'), [one]),
          ctx,
        ) as Err<Value, MathError>).error,
        isA<UnknownName>(),
      );
      expect(
        (Evaluator.evaluate(
          Call(const BuiltinRef('nope'), [one]),
          ctx,
        ) as Err<Value, MathError>).error,
        isA<UnexpectedToken>(),
      );
      expect(
        (Evaluator.evaluate(
          Call(const BuiltinRef('sin'), [one, one]),
          ctx,
        ) as Err<Value, MathError>).error,
        isA<InvalidArgument>(),
      );
      final env = Environment(
        functions: {'f': ResolvedFunction(name: 'f', param: 'x', body: one)},
      );
      final ctx2 = EvalContext(angleMode: AngleMode.deg, env: env);
      expect(
        (Evaluator.evaluate(
          Call(const UserFunctionRef('f'), [one, one]),
          ctx2,
        ) as Err<Value, MathError>).error,
        isA<InvalidArgument>(),
      );
    });

    test('degree overflow in RAD', () {
      final r = Evaluator.evaluate(
        Postfix(PostfixOp.degree, ValueLit(RealValue(1e308))),
        EvalContext(angleMode: AngleMode.rad),
      );
      expect((r as Err<Value, MathError>).error, isA<OverflowError>());
    });

    test('percent minus', () {
      expectDisplay('200-10%', '= 180');
    });

    test('a parenthesized percentage is added as a number', () {
      expectDisplay('100+10%', '= 110');
      expectDisplay('100+(10%)', '= 100,1');
      expectDisplay('100-(10%)', '= 99,9');
      expectDisplay('100+(10)%', '= 110');
    });

    test('a tower of percent signs respects the bit limit', () {
      final value = okValue(
        Evaluator.evaluate(
          parseExprOf('5${'%' * 900}'),
          EvalContext(angleMode: AngleMode.deg),
        ),
      );
      // 100^900 has 5980 bits: the value has left the exact range.
      expect(value, RealValue(0));
    });
  });

  group('builtin values', () {
    test('tan pole for real degrees', () {
      expectMathError<UndefinedError>('tan(90+e-e)');
    });

    test('DEG: huge exact angles are reduced, not overflowed', () {
      // 10^n ≡ 280 (mod 360) for n ≥ 3.
      expectDisplay('sin(1e308)', '≈ −0,984807753012');
      expectDisplay('sin(1e400)', '≈ −0,984807753012');
    });

    test('RAD tan snap', () {
      // A tiny argument keeps its tiny result.
      expectDisplay('tan(1e-20)', '≈ 1×10⁻²⁰', mode: AngleMode.rad);
      expectDisplay('tan(pi)', '= 0', mode: AngleMode.rad);
    });

    test('RAD inverse without snap', () {
      final v = (evaluateLinear(
        'asin(0.5)',
        mode: AngleMode.rad,
      ) as Ok<FormattedNumber, MathError>).value;
      expect(v.isExact, isFalse);
    });

    test('hyperbolic, large', () {
      expectDisplay('tanh(100)', '≈ 1');
      expectDisplay('tanh(-100)', '≈ −1');
      expectMathError<OverflowError>('sinh(1000)');
      expectMathError<OverflowError>('cosh(1000)');
      // asinh/acosh of 1e308 are about 709.9: the argument is not squared.
      expectDisplay('asinh(1e308)', '≈ 709,889355823');
      expectDisplay('acosh(1e308)', '≈ 709,889355823');
    });

    test('inverse hyperbolic values', () {
      expectDisplay('asinh(1)', '≈ 0,88137358702');
      expectDisplay('atanh(0.5)', '≈ 0,549306144334');
    });

    test('logarithms, approximate', () {
      expectDisplay('log(2)', '≈ 0,301029995664');
      expectDisplay('log_b(2,3)', '≈ 1,58496250072');
    });

    test('tan non-special (DEG/RAD)', () {
      expectDisplay('tan(30)', '≈ 0,57735026919');
      expectDisplay('tan(1)', '≈ 1,55740772465', mode: AngleMode.rad);
    });

    test('asin non-special (DEG)', () {
      expectDisplay('asin(0.6)', '≈ 36,8698976458');
    });

    test('tanh/acosh non-special', () {
      expectDisplay('tanh(1)', '≈ 0,761594155956');
      expectDisplay('acosh(2)', '≈ 1,31695789692');
    });

    test('EvalContext defaults (empty constructor)', () {
      final v = Evaluator.evaluate(
        parseExprOf('1+1'),
        EvalContext(angleMode: AngleMode.deg),
      );
      expect(v, isA<Ok<Value, MathError>>());
      expect((v as Ok<Value, MathError>).value, RationalValue.fromInt(2));
    });
  });
}
