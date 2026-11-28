import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// The tree evaluator (calculator) and the compiler (graph, table) must
/// agree: the same value where the expression is defined, an error on
/// one side exactly where the other gives NaN.
void main() {
  final env = Environment(
    variables: {
      'a': RationalValue(BigInt.one, BigInt.from(3)),
      'b': RationalValue.fromInt(2),
      'c': RealValue(0.75),
    },
    functions: {
      for (final (name, body) in [('f', 'x^(1/3)'), ('g', 'f(x)*f(x)+x')])
        name: ResolvedFunction(
          name: name,
          param: 'x',
          body: _parse(body, const {'f', 'g'}),
        ),
    },
  );

  final cases = <(String, List<double>)>[
    ('x^2-2*x+1', [-3, 0, 0.5, 1e8]),
    ('x^(1/3)', [-8, 0, 8]),
    ('x^a', [-8, 8]),
    ('x^(2*a)', [-8, 8]),
    ('x^c', [-2, 2]),
    ('x^0.2', [-32, 32]),
    ('x^(1/2)', [-4, 4]),
    ('x^(-1/3)', [-8, 0, 8]),
    ('x^x', [-2, -0.5, 0, 2]),
    ('0^x', [-1, 0, 1]),
    ('x^0', [-3, 0]),
    ('ln(x)^0', [-1, 0, 2]),
    ('1^ln(x)', [-1, 2]),
    ('1^(1/x)', [0, 2]),
    ('0*ln(x)', [-1, 2]),
    ('sqrt(x)', [-1, 0, 4]),
    ('root(3,x)', [-27, 27]),
    ('root(2.5,x)', [4]),
    ('root(x,8)', [-3, 0, 2.5, 3]),
    ('root(-3,x)', [-8, 8]),
    ('x!', [-1, 0, 5, 5.5, 170]),
    ('sin(x)', [0, 1e-16, 0.5, 30, 180, 360, math.pi, 100 * math.pi, 1e6]),
    ('cos(x)', [0, 60, 90, 270, math.pi / 2, 1e6]),
    ('tan(x)', [0, 45, 90, 180, 270, math.pi / 2, math.pi, 1e-20]),
    ('asin(x)', [-2, -1, 0, 0.5, 1, 1.0000000000000002, 2]),
    ('acos(x)', [-1.0000000000000002, -1, 0, 0.5, 1, 2]),
    ('atan(x)', [-1e300, -1, 0, 1e-14, 1, 1e300]),
    ('sinh(x)', [-800, -1, 1e-10, 0, 1, 700]),
    ('cosh(x)', [-800, 0, 1e-9, 1, 700]),
    ('tanh(x)', [-1000, 1e-10, 0, 30]),
    ('asinh(x)', [-1e200, -1, 1e-10, 0, 1e200]),
    ('acosh(x)', [0.5, 1, 1.0000000001, 2, 1e200]),
    ('atanh(x)', [-1, -0.5, 1e-10, 0, 0.5, 1]),
    ('ln(x)', [-1, 0, 1, 1.0000000001, 1e300]),
    ('log(x)', [-1, 0, 1, 1000]),
    ('log_b(x,8)', [-2, 0, 1, 2]),
    ('log_b(2,x)', [-8, 0, 1, 8]),
    ('1/x', [0, 4]),
    ('mod(x,3)', [-7, 7, 7.5]),
    ('mod(x,-3)', [7]),
    ('mod(x,0)', [7]),
    ('div(x,3)', [-7, 7]),
    ('div(x,0)', [7]),
    ('gcd(x,18)', [-12, 12, 12.5]),
    ('lcm(x,6)', [0, 4, 4.5]),
    ('nCr(x,2)', [-1, 1, 5, 5.5, 1e12]),
    ('nPr(x,2)', [1, 5, 1e12]),
    ('min(x,2)', [1, 3]),
    ('max(x,ln(-1))', [1]),
    ('round(x)', [-2.5, -0.5, 0.49999999999999994, 0.5, 2.5]),
    ('floor(x)', [-0.5, 2.5]),
    ('ceil(x)', [-0.5, 2.5]),
    ('abs(x)', [-3, 3]),
    ('x%', [50]),
    ('200+x%', [10]),
    ('200-x%', [10]),
    ('sin(x°)', [30, 180]),
    ('f(x)', [-8, 8]),
    ('g(g(x))', [-8, 2]),
    ('e^x', [-1000, 1, 710]),
    ('x^1000', [1.5, 10]),
    ('2^x', [0.5, 1025]),
    ('(-8)^(x/3)', [1]),
    ('-x^2', [3]),
    ('x^-2', [0, 2]),
    ('ans+pi*x', [1]),
    ('x${'+1' * 300}', [1]),
    ('1.000001^x', [-1e6, -16, 1, 15.9, 16, 1e6, 1e9]),
    ('0.999999^x', [1e6, 1e10]),
    ('1.00000001^(x*1e8)', [1, 2.5]),
    ('1.000001^1000000', [0]),
    ('(-1.000001)^1000001', [0]),
    ('(-1.000001)^x', [3, 1000001, 0.5]),
    ('(1+x)^(1/x)', [1e-6, 1e-9]),
    ('1e400^x', [-0.001, 0.001, 1]),
    ('1e-400^x', [-0.001, 0.001]),
    ('x+(10%)', [100]),
    ('x+10%', [100]),
  ];

  for (final mode in AngleMode.values) {
    test('evaluator and compiler agree (${mode.name})', () {
      for (final (source, points) in cases) {
        final expr = _parse(source, env.functions.keys.toSet());
        final compiled = Compiler.compile(expr, env, mode);
        final probed = Environment(
          variables: env.variables,
          functions: {
            ...env.functions,
            'q': ResolvedFunction(name: 'q', param: 'x', body: expr),
          },
        );
        for (final x in points) {
          final tree = Evaluator.evaluate(
            Call(const UserFunctionRef('q'), [ValueLit(RealValue(x))]),
            EvalContext(angleMode: mode, env: probed),
          );
          final c = compiled(x);
          final reason =
              '$source at x = $x (${mode.name}): '
              'compiled $c, evaluator $tree';
          switch (tree) {
            case Err():
              expect(c, isNaN, reason: reason);
            case Ok(:final value):
              final t = value.toDouble;
              expect(c.isNaN, isFalse, reason: reason);
              expect(
                (c - t).abs() <= 1e-12 * (1 + t.abs()),
                isTrue,
                reason: reason,
              );
          }
        }
      }
    });
  }
}

Expr _parse(String linear, Set<String> userFunctions) {
  final tokens =
      (LinearLexer.tokenize(linear) as Ok<List<Token>, MathError>).value;
  final stmt = (Parser.parse(
    tokens,
    userFunctions: userFunctions,
  ) as Ok<Statement, MathError>).value;
  return (stmt as ExprStatement).expr;
}
