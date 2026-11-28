import '../foundation/function_ref.dart';

import 'dart:math' as math;

import '../foundation/errors.dart';
import '../foundation/path.dart';
import '../foundation/result.dart';
import '../number/ops.dart';
import '../number/value.dart';
import '../syntax/ast.dart';
import '../syntax/builtins.dart';
import 'builtin_eval.dart';
import 'environment.dart';

/// Tree-walking interpreter on [Value] (concept 10.7).
///
/// For calculations, definitions and the live preview. Returns
/// `Result<Value, MathError>`, never throws for math errors.
abstract final class Evaluator {
  /// Maximum recursion depth (concept 10.7).
  static const int maxDepth = 256;

  /// Evaluates [expr] with [ctx].
  static Result<Value, MathError> evaluate(Expr expr, EvalContext ctx) {
    try {
      return Ok(_Evaluator(ctx).eval(expr, null, 0));
    } on _EvalError catch (e) {
      return Err(e.error);
    }
  }
}

/// Internal evaluation error (control flow, converted into a [MathError] at once).
class _EvalError implements Exception {
  _EvalError(this.error);

  /// The error.
  final MathError error;
}

class _Evaluator {
  _Evaluator(this.ctx);

  final EvalContext ctx;
  static final _half = RationalValue(BigInt.one, BigInt.two);

  Value eval(Expr e, Value? xBound, int depth) {
    if (depth > Evaluator.maxDepth) {
      throw _EvalError(RecursionTooDeep(at: e.source));
    }
    final d = depth + 1;
    switch (e) {
      case NumberLit(:final value, :final source):
        return _unwrap(ValueOps.checked(value, at: source));
      case ConstRef(:final c):
        return RealValue(c == MathConst.pi ? math.pi : math.e);
      case VarRef(:final name, :final source):
        if (name == 'x') {
          if (xBound != null) return xBound;
          throw _EvalError(UnknownName(at: source, name: 'x'));
        }
        final v = ctx.env.variables[name];
        if (v != null) return v;
        if (ctx.env.functions.containsKey(name)) {
          throw _EvalError(FunctionWithoutCall(at: source, name: name));
        }
        throw _EvalError(UnknownName(at: source, name: name));
      case AnsRef():
        return ctx.ans;
      case ValueLit(:final value):
        return value;
      case Unary(op: UnaryOp.neg, :final operand):
        return ValueOps.negate(eval(operand, xBound, d));
      case Binary():
        // The left spine of a chain (`a+b+c+…` parses left-deep) is
        // walked iteratively: a long flat sum is not deep nesting and
        // must neither hit the depth limit nor the stack.
        final spine = <Binary>[];
        Expr leftmost = e;
        while (leftmost is Binary) {
          spine.add(leftmost);
          leftmost = leftmost.left;
        }
        var acc = eval(leftmost, xBound, d);
        for (var i = spine.length - 1; i >= 0; i--) {
          final node = spine[i];
          final b = eval(node.right, xBound, d);
          final source = node.source;
          acc = _unwrap(switch (node.op) {
            BinaryOp.add => ValueOps.add(acc, b, at: source),
            BinaryOp.sub => ValueOps.sub(acc, b, at: source),
            BinaryOp.mul => ValueOps.mul(acc, b, at: source),
            BinaryOp.div => ValueOps.div(acc, b, at: source),
            BinaryOp.pow => ValueOps.pow(acc, b, at: source),
          });
        }
        return acc;
      case Postfix():
        // Postfix towers (`5%%%…`) are flat as well.
        final tower = <Postfix>[];
        Expr operand = e;
        while (operand is Postfix) {
          tower.add(operand);
          operand = operand.operand;
        }
        var v = eval(operand, xBound, d);
        for (var i = tower.length - 1; i >= 0; i--) {
          final node = tower[i];
          v = switch (node.op) {
            PostfixOp.factorial => _unwrap(
              ValueOps.factorial(v, at: node.source),
            ),
            PostfixOp.percent => _unwrap(ValueOps.percent(v, at: node.source)),
            PostfixOp.degree => _degree(v, node.source),
          };
        }
        return v;
      case PercentOf(:final op, :final base, :final percent, :final source):
        final a = eval(base, xBound, d);
        final b = eval(percent, xBound, d);
        final hundred = RationalValue.fromInt(100);
        final one = RationalValue.fromInt(1);
        final frac = _unwrap(ValueOps.div(b, hundred, at: source));
        final factor = _unwrap(
          op == BinaryOp.add
              ? ValueOps.add(one, frac, at: source)
              : ValueOps.sub(one, frac, at: source),
        );
        return _unwrap(ValueOps.mul(a, factor, at: source));
      case Call(:final function, :final args, :final source):
        final evaluated = [for (final arg in args) eval(arg, xBound, d)];
        if (function case UserFunctionRef(:final name)) {
          final fn = ctx.env.functions[name];
          if (fn == null) {
            throw _EvalError(UnknownName(at: source, name: name));
          }
          if (evaluated.length != 1) {
            throw _EvalError(
              InvalidArgument(at: source, fn: name, reason: 'arity'),
            );
          }
          return eval(fn.body, evaluated[0], d);
        }
        final functionId = function.id;
        final builtin = Builtins.byId[functionId];
        final evalValue = BuiltinEval.value[functionId];
        if (builtin == null || evalValue == null) {
          throw _EvalError(UnexpectedToken(at: source, found: functionId));
        }
        if (evaluated.length != builtin.arity) {
          throw _EvalError(
            InvalidArgument(at: source, fn: functionId, reason: 'arity'),
          );
        }
        return _unwrap(evalValue(evaluated, ctx.angleMode, source, ctx.random));
      case RootExpr(:final index, :final radicand, :final source):
        final rad = eval(radicand, xBound, d);
        if (index == null) {
          return _unwrap(ValueOps.pow(rad, _half, at: source, fn: 'sqrt'));
        }
        final n = ValueOps.asBigInt(eval(index, xBound, d));
        if (n == null || n == BigInt.zero) {
          throw _EvalError(
            InvalidArgument(
              at: source,
              fn: 'root',
              reason: n == null ? 'integer' : 'nonzero',
            ),
          );
        }
        return _unwrap(
          ValueOps.pow(
            rad,
            RationalValue(BigInt.one, n),
            at: source,
            fn: 'root',
          ),
        );
    }
  }

  Value _degree(Value v, EditorPath? at) {
    if (ctx.angleMode == AngleMode.deg) return v;
    final r = v.toDouble * math.pi / 180;
    if (!r.isFinite) throw _EvalError(OverflowError(at: at));
    return RealValue(r);
  }

  Value _unwrap(Result<Value, MathError> r) => switch (r) {
    Ok(:final value) => value,
    Err(:final error) => throw _EvalError(error),
  };
}
