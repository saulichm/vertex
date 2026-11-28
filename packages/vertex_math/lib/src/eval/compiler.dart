import '../foundation/function_ref.dart';

import 'dart:math' as math;

import '../foundation/result.dart';
import '../number/ops.dart';
import '../number/value.dart';
import '../syntax/ast.dart';
import '../syntax/builtins.dart';
import 'builtin_eval.dart';
import 'environment.dart';

/// Compiled function: fast double evaluation for graph, table, mini
/// graph and POI search. NaN where the expression is undefined.
typedef CompiledFn = double Function(double x);

/// Compiler: builds a tree of Dart closures once (concept 10.7).
///
/// `double` only, no allocation per call, NaN for undefined values, no
/// exceptions. Each user function body is compiled once and called by
/// value (the argument is evaluated once per call), variables are
/// embedded as constants.
abstract final class Compiler {
  /// Compiles [expr] with [env], [mode] and [ans].
  static CompiledFn compile(
    Expr expr,
    Environment env,
    AngleMode mode, {
    Value? ans,
    math.Random? random,
  }) {
    final c = _Compiler(
      env,
      mode,
      random ?? math.Random(),
      ans ?? RationalValue.fromInt(0),
    );
    final fn = c.build(expr, 'x');
    return (x) {
      final r = fn(x);
      return r.isFinite ? r : double.nan;
    };
  }
}

class _Compiler {
  _Compiler(this.env, this.mode, this.random, this.ans);

  final Environment env;
  final AngleMode mode;
  final math.Random random;
  final Value ans;

  /// Path guard against cycles (defensive; cycles are detected at commit).
  final Set<String> _compiling = {};

  /// Compiled bodies of the user functions, each a function of its own
  /// parameter (`null` for a body that is part of a cycle).
  final Map<String, CompiledFn?> _bodies = {};

  /// Compiles [e]; [param] is the name of the free variable.
  CompiledFn build(Expr e, String param) {
    switch (e) {
      case NumberLit(:final value):
        final c = value.toDouble;
        return (_) => c;
      case ConstRef(:final c):
        final k = c == MathConst.pi ? math.pi : math.e;
        return (_) => k;
      case VarRef(:final name):
        if (name == param) return (x) => x;
        final v = env.variables[name];
        if (v == null) return (_) => double.nan;
        final c = v.toDouble;
        return (_) => c;
      case AnsRef():
        final c = ans.toDouble;
        return (_) => c;
      case ValueLit(:final value):
        final c = value.toDouble;
        return (_) => c;
      case Unary(op: UnaryOp.neg, :final operand):
        final f = build(operand, param);
        return (x) => -f(x);
      case Binary():
        return _binaryChain(e, param);
      case Postfix():
        // Built iteratively (postfix towers are flat, see the evaluator).
        final tower = <Postfix>[];
        Expr operand = e;
        while (operand is Postfix) {
          tower.add(operand);
          operand = operand.operand;
        }
        var f = build(operand, param);
        for (var i = tower.length - 1; i >= 0; i--) {
          f = _postfix(tower[i].op, f);
        }
        return f;
      case PercentOf(:final op, :final base, :final percent):
        final b = build(base, param);
        final p = build(percent, param);
        if (op == BinaryOp.add) {
          return (x) => b(x) * (1 + p(x) / 100);
        }
        return (x) => b(x) * (1 - p(x) / 100);
      case Call(:final function, :final args):
        if (function case UserFunctionRef(:final name)) {
          return _userCall(name, args, param);
        }
        final functionId = function.id;
        final builtin = Builtins.byId[functionId];
        if (builtin == null || args.length != builtin.arity) {
          return (_) => double.nan;
        }
        // One closure shape per arity: the arguments are passed directly,
        // nothing is allocated per call.
        final fn0 = BuiltinEval.double0[functionId];
        final fn1 = BuiltinEval.double1[functionId];
        final fn2 = BuiltinEval.double2[functionId];
        if (args.isEmpty && fn0 != null) {
          final rng = random;
          return (_) => fn0(rng);
        }
        if (args.length == 1 && fn1 != null) {
          final a = build(args[0], param);
          final m = mode;
          return (x) => fn1(a(x), m);
        }
        if (args.length == 2 && fn2 != null) {
          final a = build(args[0], param);
          final b = build(args[1], param);
          return (x) => fn2(a(x), b(x));
        }
        return (_) => double.nan;
      case RootExpr(:final index, :final radicand):
        final rad = build(radicand, param);
        if (index == null) {
          return (x) => math.sqrt(rad(x));
        }
        final idx = build(index, param);
        return (x) {
          final n = idx(x);
          // Like the evaluator: the index must be a non-zero integer.
          if (n == 0 || !n.isFinite || n != n.roundToDouble()) {
            return double.nan;
          }
          final v = rad(x);
          // Odd roots of negative values (consistent with the evaluator).
          if (v < 0 && _isOddInteger(n)) {
            return -math.pow(-v, 1 / n).toDouble();
          }
          return math.pow(v, 1 / n).toDouble();
        };
    }
  }

  /// Chains shorter than this are compiled as nested closures (fastest);
  /// longer ones as a loop over steps, so that neither compiling nor
  /// calling recurses along the length of the chain.
  static const int _maxNestedChain = 32;

  /// Compiles a binary node together with its left spine (`a+b+c+…`).
  CompiledFn _binaryChain(Binary e, String param) {
    final spine = <Binary>[];
    Expr leftmost = e;
    while (leftmost is Binary) {
      spine.add(leftmost);
      leftmost = leftmost.left;
    }
    final first = build(leftmost, param);
    if (spine.length <= _maxNestedChain) {
      var f = first;
      for (var i = spine.length - 1; i >= 0; i--) {
        f = _binary(spine[i], f, param);
      }
      return f;
    }
    final steps = [
      for (var i = spine.length - 1; i >= 0; i--) _step(spine[i], param),
    ];
    return (x) {
      var acc = first(x);
      for (var i = 0; i < steps.length; i++) {
        acc = steps[i](acc, x);
      }
      return acc;
    };
  }

  CompiledFn _binary(Binary node, CompiledFn l, String param) {
    final right = node.right;
    switch (node.op) {
      case BinaryOp.add:
        final r = build(right, param);
        return (x) => l(x) + r(x);
      case BinaryOp.sub:
        final r = build(right, param);
        return (x) => l(x) - r(x);
      case BinaryOp.mul:
        final r = build(right, param);
        return (x) => l(x) * r(x);
      case BinaryOp.div:
        final r = build(right, param);
        return (x) {
          final b = r(x);
          if (b == 0) return double.nan;
          return l(x) / b;
        };
      case BinaryOp.pow:
        final step = _powStep(node, param);
        return (x) => step(l(x), x);
    }
  }

  /// One link of a long chain: combines the value so far with the right
  /// operand at `x`.
  double Function(double acc, double x) _step(Binary node, String param) {
    if (node.op == BinaryOp.pow) return _powStep(node, param);
    final r = build(node.right, param);
    return switch (node.op) {
      BinaryOp.add => (acc, x) => acc + r(x),
      BinaryOp.sub => (acc, x) => acc - r(x),
      BinaryOp.mul => (acc, x) => acc * r(x),
      _ => (acc, x) {
        final b = r(x);
        return b == 0 ? double.nan : acc / b;
      },
    };
  }

  /// The power [node] as a function of the value of its base and `x`.
  ///
  /// Exact constants are treated like in the evaluator ([ValueOps.pow]),
  /// so calculator, table and graph agree: a constant power is computed
  /// once, a constant base near 1 or outside the double range goes
  /// through its exact logarithm, and a constant exponent p/q is taken
  /// exactly, with odd q giving the real root for a negative base as
  /// well (³√−9 ≈ −2.08).
  double Function(double base, double x) _powStep(Binary node, String param) {
    final b = _exactConst(node.left, param);
    final e = _exactConst(node.right, param);
    if (b != null && e != null) {
      final c = switch (ValueOps.pow(b, e)) {
        Ok(:final value) => value.toDouble,
        Err() => double.nan,
      };
      return (_, _) => c;
    }
    if (e != null) {
      // The exact exponent, not the double of its expression
      // (1/3 + 1/3 + 1/3 is 1).
      final p = e.toDouble;
      final oddRoot = e.den.isOdd;
      final negate = e.num.isOdd;
      return (b, _) {
        if (b.isNaN) return double.nan;
        if (b >= 0 || !oddRoot) return math.pow(b, p).toDouble();
        final m = math.pow(-b, p).toDouble();
        return negate ? -m : m;
      };
    }
    final r = build(node.right, param);
    if (b != null && !b.isNegative && !b.isZero) {
      // Whatever the exponent (a base outside the double range), or only
      // for a large one (a base near 1).
      final viaLogAlways = ValueOps.powerUsesLog(b, 0);
      if (viaLogAlways || ValueOps.powerUsesLog(b, double.infinity)) {
        final lnB = ValueOps.ln(b);
        final bD = b.toDouble;
        return (_, x) {
          final exponent = r(x);
          if (exponent.isNaN) return double.nan;
          return viaLogAlways || exponent.abs() >= ValueOps.logPowerExponent
              ? math.exp(exponent * lnB)
              : math.pow(bD, exponent).toDouble();
        };
      }
    }
    return (b, x) {
      final exponent = r(x);
      // math.pow(NaN, 0) and math.pow(1, NaN) are 1: an undefined operand
      // must stay undefined (the evaluator reports its error).
      if (b.isNaN || exponent.isNaN) return double.nan;
      return math.pow(b, exponent).toDouble();
    };
  }

  CompiledFn _postfix(PostfixOp op, CompiledFn f) {
    switch (op) {
      case PostfixOp.factorial:
        return (x) {
          final v = f(x);
          if (!v.isFinite || v != v.roundToDouble() || v < 0 || v > 170) {
            return double.nan;
          }
          var acc = 1.0;
          for (var i = 2; i <= v.toInt(); i++) {
            acc *= i;
          }
          return acc;
        };
      case PostfixOp.percent:
        return (x) => f(x) / 100;
      case PostfixOp.degree:
        if (mode == AngleMode.deg) return f;
        return (x) => f(x) * math.pi / 180;
    }
  }

  CompiledFn _userCall(String name, List<Expr> args, String param) {
    final fn = env.functions[name];
    if (fn == null || args.length != 1) return (_) => double.nan;
    final body = _bodyOf(fn);
    if (body == null) return (_) => double.nan;
    final argFn = build(args[0], param);
    // Call by value: the argument is evaluated once, however often the
    // body uses its parameter.
    return (x) => body(argFn(x));
  }

  /// Compiled body of [fn], built once per compilation.
  CompiledFn? _bodyOf(ResolvedFunction fn) {
    final name = fn.name;
    if (_bodies.containsKey(name)) return _bodies[name];
    if (!_compiling.add(name)) return null;
    try {
      return _bodies[name] = build(fn.body, fn.param);
    } finally {
      _compiling.remove(name);
    }
  }

  /// Exact value of a constant expression made of number literals,
  /// exact variables, exact chips, an exact `ans` and basic arithmetic
  /// (e.g. `1/3`, `-2/5`, `a` with a ≔ 1/3), otherwise `null`.
  ///
  /// The left spine of a chain (`1+1+…`) is folded in a loop, so a long
  /// flat chain does not recurse along its length.
  RationalValue? _exactConst(Expr e, String param) {
    switch (e) {
      case NumberLit(:final value):
        return value;
      case ValueLit(:final value):
        return value is RationalValue ? value : null;
      case AnsRef():
        final a = ans;
        return a is RationalValue ? a : null;
      case VarRef(:final name):
        if (name == param) return null;
        final v = env.variables[name];
        return v is RationalValue ? v : null;
      case Unary(op: UnaryOp.neg, :final operand):
        final v = _exactConst(operand, param);
        return v == null ? null : RationalValue(-v.num, v.den);
      case Binary():
        final spine = <Binary>[];
        Expr leftmost = e;
        while (leftmost is Binary) {
          if (leftmost.op == BinaryOp.pow) return null;
          spine.add(leftmost);
          leftmost = leftmost.left;
        }
        var acc = _exactConst(leftmost, param);
        for (var i = spine.length - 1; i >= 0 && acc != null; i--) {
          final b = _exactConst(spine[i].right, param);
          if (b == null) return null;
          final r = switch (spine[i].op) {
            BinaryOp.add => ValueOps.add(acc, b),
            BinaryOp.sub => ValueOps.sub(acc, b),
            BinaryOp.mul => ValueOps.mul(acc, b),
            _ => ValueOps.div(acc, b),
          };
          acc = switch (r) {
            Ok(value: final RationalValue v) => v,
            _ => null,
          };
        }
        return acc;
      default:
        return null;
    }
  }

  static bool _isOddInteger(double n) {
    if (!n.isFinite || n.abs() >= 1e15) return false;
    if (n != n.roundToDouble()) return false;
    return n.round().isOdd;
  }
}
