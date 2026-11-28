import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/src/eval/builtin_eval.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

void main() {
  group('Compiler', () {
    test('basic arithmetic and x', () {
      final f = Compiler.compile(
        parseExprOf('x^2-2'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(3), closeTo(7, 1e-12));
      expect(f(0), closeTo(-2, 1e-12));
    });

    test('constants and variables embedded', () {
      final env = Environment(
        variables: {'a': RationalValue(BigInt.from(3), BigInt.two)},
      );
      final f = Compiler.compile(parseExprOf('a*x+pi'), env, AngleMode.rad);
      expect(f(2), closeTo(3 + math.pi, 1e-12));
    });

    test('unknown variable → NaN', () {
      final f = Compiler.compile(
        parseExprOf('b+1'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(0), isNaN);
    });

    test('division by zero → NaN', () {
      final f = Compiler.compile(
        parseExprOf('1/x'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(0), isNaN);
      expect(f(2), closeTo(0.5, 1e-15));
    });

    test('gaps in the domain → NaN', () {
      final f = Compiler.compile(
        parseExprOf('sqrt(x)'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(-1), isNaN);
      expect(f(4), closeTo(2, 1e-12));
      final g = Compiler.compile(
        parseExprOf('ln(x)'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(g(0), isNaN);
    });

    test('odd roots of negative values', () {
      final f = Compiler.compile(
        parseExprOf('root(3,x)'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(-8), closeTo(-2, 1e-12));
      expect(f(8), closeTo(2, 1e-12));
    });

    test('user functions inline with binding', () {
      final env = Environment(
        functions: {
          'f': ResolvedFunction(
            name: 'f',
            param: 'x',
            body: parseExprOf('x^2'),
          ),
        },
      );
      final f = Compiler.compile(
        parseExprOf('f(x+1)', userFunctions: {'f'}),
        env,
        AngleMode.deg,
      );
      expect(f(2), closeTo(9, 1e-12));
    });

    test('cycles defensively NaN', () {
      final env = Environment(
        functions: {
          'f': ResolvedFunction(
            name: 'f',
            param: 'x',
            body: parseExprOf('g(x)', userFunctions: {'g'}),
          ),
          'g': ResolvedFunction(
            name: 'g',
            param: 'x',
            body: parseExprOf('f(x)', userFunctions: {'f'}),
          ),
        },
      );
      final f = Compiler.compile(
        parseExprOf('f(x)', userFunctions: {'f'}),
        env,
        AngleMode.deg,
      );
      expect(f(1), isNaN);
    });

    test('angle mode DEG/RAD', () {
      final deg = Compiler.compile(
        parseExprOf('sin(x)'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(deg(30), closeTo(0.5, 1e-12));
      final rad = Compiler.compile(
        parseExprOf('sin(x)'),
        Environment.empty,
        AngleMode.rad,
      );
      expect(rad(math.pi / 6), closeTo(0.5, 1e-12));
    });

    test('factorial and postfix', () {
      final f = Compiler.compile(
        parseExprOf('x!'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(5), closeTo(120, 1e-9));
      expect(f(5.5), isNaN);
      final g = Compiler.compile(
        parseExprOf('200+x%'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(g(10), closeTo(220, 1e-12));
    });

    test('rand returns values in [0,1)', () {
      final f = Compiler.compile(
        parseExprOf('rand()'),
        Environment.empty,
        AngleMode.deg,
      );
      for (var i = 0; i < 10; i++) {
        final v = f(0);
        expect(v, greaterThanOrEqualTo(0));
        expect(v, lessThan(1));
      }
    });

    test('consistent with the evaluator: root, mod, round, gcd', () {
      double at(String linear, double x) => Compiler.compile(
        parseExprOf(linear),
        Environment.empty,
        AngleMode.rad,
      )(x);
      expect(at('x^(1/3)', -9), closeTo(-2.080083823051904, 1e-15));
      expect(at('x^(2/3)', -8), closeTo(4, 1e-12));
      expect(at('x^(1/2)', -4), isNaN);
      expect(at('mod(x,-3)', 7), -2);
      expect(at('mod(x,3)', -7), 2);
      expect(at('round(x)', 0.49999999999999994), 0);
      expect(at('round(x)', -2.5), -3);
      expect(at('gcd(x,4)', 2147483648), 4);
    });

    test('infinity → NaN', () {
      final f = Compiler.compile(
        parseExprOf('10^x'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(1000), isNaN);
    });

    test('DEG trig: exact values on the 30°/45° grid, NaN at tan poles', () {
      double at(String linear, double x) => Compiler.compile(
        parseExprOf(linear),
        Environment.empty,
        AngleMode.deg,
      )(x);
      expect(at('sin(x)', 180), 0);
      expect(at('sin(x)', 360), 0);
      expect(at('sin(x)', 720), 0);
      expect(at('sin(x)', 30), 0.5);
      expect(at('sin(x)', -30), -0.5);
      expect(at('sin(x)', 270), -1);
      expect(at('cos(x)', 90), 0);
      expect(at('cos(x)', 270), 0);
      expect(at('cos(x)', 60), 0.5);
      expect(at('cos(x)', -180), -1);
      expect(at('tan(x)', 180), 0);
      expect(at('tan(x)', 45), 1);
      expect(at('tan(x)', 135), -1);
      expect(at('tan(x)', 90), isNaN);
      expect(at('tan(x)', -270), isNaN);
      expect(at('sin(x)', 31), closeTo(0.5150380749100542, 1e-15));
    });

    test('RAD trig: same snap as the evaluator', () {
      double at(String linear, double x) => Compiler.compile(
        parseExprOf(linear),
        Environment.empty,
        AngleMode.rad,
      )(x);
      expect(at('sin(x)', math.pi), 0);
      expect(at('cos(x)', math.pi / 2), 0);
      expect(at('tan(x)', math.pi), 0);
      expect(at('tan(x)', math.pi / 2), isNaN);
      expect(at('sin(x)', 100 * math.pi), 0);
      expect(at('sin(x)', 1e-16), 1e-16);
      expect(at('tan(x)', 1e-20), 1e-20);
    });

    test('user functions are called by value: nesting stays linear', () {
      final env = Environment(
        functions: {
          'f': ResolvedFunction(
            name: 'f',
            param: 'x',
            body: parseExprOf('x*x+x'),
          ),
        },
      );
      final nested = '${'f(' * 28}x${')' * 28}';
      final watch = Stopwatch()..start();
      final f = Compiler.compile(
        parseExprOf(nested, userFunctions: {'f'}),
        env,
        AngleMode.rad,
      );
      var expected = 1e-15;
      for (var i = 0; i < 28; i++) {
        expected = expected * expected + expected;
      }
      expect(f(1e-15), closeTo(expected, 1e-27));
      expect(watch.elapsedMilliseconds, lessThan(5000));
    });

    test('a chain of definitions compiles each body once', () {
      const names = [
        'a',
        'b',
        'c',
        'd',
        'f',
        'g',
        'h',
        'j',
        'k',
        'l',
        'm',
        'n',
      ];
      final functions = <String, ResolvedFunction>{};
      for (var i = 0; i < names.length; i++) {
        final previous = i == 0 ? '' : names[i - 1];
        functions[names[i]] = ResolvedFunction(
          name: names[i],
          param: 'x',
          body: parseExprOf(
            i == 0 ? 'x+1' : '$previous(x)+$previous(x)+$previous(x)',
            userFunctions: names.toSet(),
          ),
        );
      }
      final env = Environment(functions: functions);
      final watch = Stopwatch()..start();
      final f = Compiler.compile(
        parseExprOf('n(x)', userFunctions: names.toSet()),
        env,
        AngleMode.rad,
      );
      expect(watch.elapsedMilliseconds, lessThan(2000));
      expect(f(1), 2.0 * 177147);
    });

    test('a long constant chain in an exponent compiles', () {
      // x^(1+1+…+1): the constant exponent is folded without recursion.
      final exponent = sumChain(NumberLit(RationalValue.fromInt(1)), 49999);
      final f = Compiler.compile(
        Binary(BinaryOp.pow, const VarRef('x'), exponent),
        Environment.empty,
        AngleMode.rad,
      );
      expect(f(1), 1);
      expect(f(1.00001), closeTo(math.exp(50000 * math.log(1.00001)), 1e-12));
      // Folded exactly: 1/3 + … + 1/3 (3000 times) is the integer 1000.
      Expr thirds = parseExprOf('1/3');
      for (var i = 1; i < 3000; i++) {
        thirds = Binary(BinaryOp.add, thirds, parseExprOf('1/3'));
      }
      final g = Compiler.compile(
        Binary(BinaryOp.pow, const VarRef('x'), thirds),
        Environment.empty,
        AngleMode.rad,
      );
      expect(g(-1), 1);
    });

    test('very long chains compile and evaluate without recursion', () {
      final f = Compiler.compile(
        sumChain(const VarRef('x'), 30000),
        Environment.empty,
        AngleMode.rad,
      );
      expect(f(1), 30001);
      final g = Compiler.compile(
        parseExprOf('x${'*2/2-0' * 200}^2'),
        Environment.empty,
        AngleMode.rad,
      );
      expect(g(3), 3);
      final h = Compiler.compile(
        parseExprOf('x-1-1-1/2'),
        Environment.empty,
        AngleMode.rad,
      );
      expect(h(3), 0.5);
    });

    test('consistent with the evaluator: exact exponent from a variable', () {
      final env = Environment(
        variables: {'a': RationalValue(BigInt.one, BigInt.from(3))},
      );
      double at(String linear, double x, {Value? ans}) => Compiler.compile(
        parseExprOf(linear),
        env,
        AngleMode.rad,
        ans: ans,
      )(x);
      expect(at('x^a', -8), closeTo(-2, 1e-12));
      expect(at('x^(2*a)', -8), closeTo(4, 1e-12));
      expect(
        at('x^ans', -8, ans: RationalValue(BigInt.one, BigInt.from(3))),
        closeTo(-2, 1e-12),
      );
      expect(at('x^ans', -8, ans: RealValue(1 / 3)), isNaN);
    });

    test('consistent with the evaluator: undefined operands of a power', () {
      double at(String linear, double x) => Compiler.compile(
        parseExprOf(linear),
        Environment.empty,
        AngleMode.rad,
      )(x);
      expect(at('ln(x)^0', -1), isNaN);
      expect(at('1^ln(x)', -1), isNaN);
      expect(at('1^(1/x)', 0), isNaN);
      expect(at('x^0', 0), 1);
    });

    test('consistent with the evaluator: root index must be an integer', () {
      double at(String linear, double x) => Compiler.compile(
        parseExprOf(linear),
        Environment.empty,
        AngleMode.rad,
      )(x);
      expect(at('root(2.5,x)', 4), isNaN);
      expect(at('root(x,8)', 2.5), isNaN);
      expect(at('root(x,8)', 3), closeTo(2, 1e-12));
      expect(at('root(3,x)', -27), closeTo(-3, 1e-12));
    });

    test('asin/acos: edge tolerance like the evaluator', () {
      double at(String linear, double x) => Compiler.compile(
        parseExprOf(linear),
        Environment.empty,
        AngleMode.rad,
      )(x);
      expect(at('asin(x)', 1.0000000000000002), closeTo(math.pi / 2, 1e-15));
      expect(at('acos(x)', -1.0000000000000002), closeTo(math.pi, 1e-15));
      expect(at('asin(x)', 1.000001), isNaN);
      expect(at('acos(x)', double.nan), isNaN);
    });

    test('every function builtin has a value kernel and the double kernel '
        'of its arity', () {
      for (final b in Builtins.all) {
        final kernels = [
          BuiltinEval.double0[b.id],
          BuiltinEval.double1[b.id],
          BuiltinEval.double2[b.id],
        ];
        final isFunction = b.kind == BuiltinKind.function;
        expect(BuiltinEval.value[b.id] != null, isFunction, reason: b.id);
        for (var arity = 0; arity < kernels.length; arity++) {
          expect(
            kernels[arity] != null,
            isFunction && arity == b.arity,
            reason: '${b.id}: kernel for arity $arity',
          );
        }
      }
      expect(BuiltinEval.double1['abs']!(-3, AngleMode.rad), 3);
      expect(BuiltinEval.double2['log_base']!(2, 8), closeTo(3, 1e-15));
      expect(BuiltinEval.double2['mod']!(-7, 3), 2);
    });

    test('no kernel without a registry entry', () {
      final ids = {
        ...BuiltinEval.value.keys,
        ...BuiltinEval.double0.keys,
        ...BuiltinEval.double1.keys,
        ...BuiltinEval.double2.keys,
      };
      expect(ids.difference(Builtins.byId.keys.toSet()), isEmpty);
    });
  });

  group('builtin calls (DEG)', () {
    CompiledFn compile(String linear, {Environment? env}) => Compiler.compile(
      parseExprOf(
        linear,
        userFunctions: (env ?? Environment.empty).functions.keys.toSet(),
      ),
      env ?? Environment.empty,
      AngleMode.deg,
    );

    test('integer', () {
      expect(compile('nCr(x,2)')(5), closeTo(10, 1e-9));
      expect(compile('nCr(x,2)')(5.5), isNaN);
      expect(compile('nPr(x,2)')(5), closeTo(20, 1e-9));
      expect(compile('gcd(x,2)')(6), closeTo(2, 1e-9));
      expect(compile('gcd(x,2)')(6.5), isNaN);
      expect(compile('lcm(x,2)')(3), closeTo(6, 1e-9));
      expect(compile('mod(x,3)')(7), closeTo(1, 1e-9));
      expect(compile('mod(x,0)')(7), isNaN);
    });

    test('rounding and absolute value', () {
      expect(compile('round(x)')(2.5), closeTo(3, 1e-9));
      expect(compile('round(x)')(-2.5), closeTo(-3, 1e-9));
      expect(compile('round(0/0)')(0), isNaN);
      expect(compile('floor(x)')(2.9), closeTo(2, 1e-9));
      expect(compile('ceil(x)')(2.1), closeTo(3, 1e-9));
      expect(compile('abs(x)')(-3), closeTo(3, 1e-9));
    });

    test('transcendental', () {
      expect(compile('asinh(x)')(1), closeTo(0.88137358702, 1e-9));
      expect(compile('acosh(x)')(0.5), isNaN);
      expect(compile('atanh(x)')(2), isNaN);
      expect(compile('log(x)')(-1), isNaN);
      expect(compile('log_b(x,3)')(1), isNaN);
      expect(compile('log_b(x,3)')(2), closeTo(1.58496250072, 1e-9));
      expect(compile('sinh(x)')(1000), isNaN);
      expect(compile('tanh(x)')(100), closeTo(1, 1e-9));
      expect(compile('asin(x)')(2), isNaN);
      expect(compile('acos(x)')(0), closeTo(90, 1e-9));
      expect(compile('atan(x)')(1), closeTo(45, 1e-9));
    });

    test('ans, chip, unary, postfix', () {
      final withAns = Compiler.compile(
        parseExprOf('x+ans'),
        Environment.empty,
        AngleMode.deg,
        ans: RationalValue.fromInt(5),
      );
      expect(withAns(1), closeTo(6, 1e-12));
      final chip = Compiler.compile(
        ValueLit(RationalValue(BigInt.from(3), BigInt.two)),
        Environment.empty,
        AngleMode.deg,
      );
      expect(chip(99), closeTo(1.5, 1e-15));
      expect(compile('-x')(3), closeTo(-3, 1e-15));
      expect(compile('x%')(50), closeTo(0.5, 1e-15));
      expect(compile('x°')(30), closeTo(30, 1e-12));
      final radDeg = Compiler.compile(
        parseExprOf('x°'),
        Environment.empty,
        AngleMode.rad,
      );
      expect(radDeg(30), closeTo(math.pi / 6, 1e-15));
      expect(compile('200-x%')(10), closeTo(180, 1e-12));
    });

    test('invalid calls → NaN', () {
      final one = NumberLit(RationalValue.fromInt(1));
      final bad = Compiler.compile(
        Call(const BuiltinRef('nope'), [one]),
        Environment.empty,
        AngleMode.deg,
      );
      expect(bad(0), isNaN);
      final arity = Compiler.compile(
        Call(const BuiltinRef('sin'), [one, one]),
        Environment.empty,
        AngleMode.deg,
      );
      expect(arity(0), isNaN);
      final unknownUser = Compiler.compile(
        Call(const UserFunctionRef('z'), [one]),
        Environment.empty,
        AngleMode.deg,
      );
      expect(unknownUser(0), isNaN);
    });
  });

  group('constant builtin calls', () {
    double compile(String linear, AngleMode mode) =>
        Compiler.compile(parseExprOf(linear), Environment.empty, mode)(0);

    test('cos/tan/asin', () {
      expect(compile('cos(60)', AngleMode.deg), closeTo(0.5, 1e-12));
      expect(
        compile('tan(30)', AngleMode.deg),
        closeTo(math.tan(math.pi / 6), 1e-12),
      );
      expect(compile('asin(0.5)', AngleMode.deg), closeTo(30, 1e-9));
    });

    test('cosh/acosh/atanh', () {
      expect(compile('cosh(0)', AngleMode.deg), closeTo(1, 1e-12));
      expect(compile('acosh(1)', AngleMode.deg), closeTo(0, 1e-12));
      expect(compile('atanh(0)', AngleMode.deg), closeTo(0, 1e-12));
    });

    test('nCr beyond the order → NaN', () {
      final f = Compiler.compile(
        parseExprOf('nCr(2,x)'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(f(5), isNaN);
      expect(f(2.5), isNaN);
      expect(f(double.nan), isNaN);
      expect(f(1), closeTo(2, 1e-12));
    });

    test('min/max with a NaN operand → NaN', () {
      final lo = Compiler.compile(
        parseExprOf('min(x,1)'),
        Environment.empty,
        AngleMode.deg,
      );
      final hi = Compiler.compile(
        parseExprOf('max(x,1)'),
        Environment.empty,
        AngleMode.deg,
      );
      final nanArg = Compiler.compile(
        parseExprOf('min(x,0/0)'),
        Environment.empty,
        AngleMode.deg,
      );
      expect(nanArg(1), isNaN);
      expect(lo(double.nan), isNaN);
      expect(hi(double.nan), isNaN);
      expect(lo(2), closeTo(1, 1e-12));
      expect(hi(2), closeTo(2, 1e-12));
    });
  });
}
