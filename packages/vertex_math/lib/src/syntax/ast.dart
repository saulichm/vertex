import '../foundation/function_ref.dart';

import 'package:meta/meta.dart';

import '../foundation/path.dart';
import '../number/value.dart';

/// Mathematical constant.
enum MathConst {
  /// The constant π.
  pi,

  /// Euler's number e.
  e,
}

/// Expression (concept 11.2).
///
/// [source] links the node to the editor position for error messages.
sealed class Expr {
  const Expr({this.source});

  /// Editor position of this node, if known.
  final EditorPath? source;
}

/// Number literal (always exactly rational).
@immutable
final class NumberLit extends Expr {
  /// Creates a number literal.
  const NumberLit(this.value, {super.source, this.sci});

  /// The exact value.
  final RationalValue value;

  /// Mantissa and power of ten of a literal written in E notation
  /// (`6.022e23`), otherwise `null`.
  ///
  /// Presentation only (a pasted number keeps its notation): [value] is
  /// the product, and equality ignores this field.
  final ({RationalValue mantissa, int exponent})? sci;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is NumberLit && other.value == value);

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'NumberLit($value)';
}

/// Constant reference (`π`, `e`).
@immutable
final class ConstRef extends Expr {
  /// Creates a constant reference.
  const ConstRef(this.c, {super.source});

  /// The constant.
  final MathConst c;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ConstRef && other.c == c);

  @override
  int get hashCode => c.hashCode;

  @override
  String toString() => 'ConstRef($c)';
}

/// Variable reference (including `x`).
@immutable
final class VarRef extends Expr {
  /// Creates a variable reference.
  const VarRef(this.name, {super.source});

  /// The variable name.
  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is VarRef && other.name == name);

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'VarRef($name)';
}

/// Reference to the last result (`ans`).
@immutable
final class AnsRef extends Expr {
  /// Creates an `ans` reference.
  const AnsRef({super.source});

  @override
  bool operator ==(Object other) => identical(this, other) || other is AnsRef;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'AnsRef()';
}

/// Literal value from a value chip.
@immutable
final class ValueLit extends Expr {
  /// Creates a value literal.
  const ValueLit(this.value, {super.source});

  /// The full-precision value.
  final Value value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ValueLit && other.value == value);

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'ValueLit($value)';
}

/// Unary operators.
enum UnaryOp {
  /// Unary minus.
  neg,
}

/// Unary expression.
@immutable
final class Unary extends Expr {
  /// Creates a unary expression.
  const Unary(this.op, this.operand, {super.source});

  /// The operator.
  final UnaryOp op;

  /// The operand.
  final Expr operand;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Unary && other.op == op && other.operand == operand);

  @override
  int get hashCode => Object.hash(op, operand);

  @override
  String toString() => 'Unary($op, $operand)';
}

/// Binary operators.
enum BinaryOp {
  /// Addition.
  add,

  /// Subtraction.
  sub,

  /// Multiplication.
  mul,

  /// Division.
  div,

  /// Power.
  pow,
}

/// Binary expression.
@immutable
final class Binary extends Expr {
  /// Creates a binary expression.
  const Binary(
    this.op,
    this.left,
    this.right, {
    super.source,
    this.implicit = false,
    this.structural = false,
  });

  /// The operator.
  final BinaryOp op;

  /// Left operand.
  final Expr left;

  /// Right operand.
  final Expr right;

  /// `true` for implicit multiplication (`2x`).
  final bool implicit;

  /// `true` for structure nodes (fraction/power from the editor).
  final bool structural;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Binary &&
          other.op == op &&
          other.left == left &&
          other.right == right &&
          other.implicit == implicit &&
          other.structural == structural);

  @override
  int get hashCode => Object.hash(op, left, right, implicit, structural);

  @override
  String toString() => 'Binary($op, $left, $right)';
}

/// Postfix operators.
enum PostfixOp {
  /// Factorial (`!`).
  factorial,

  /// Percent (`%`).
  percent,

  /// Degree (`°`).
  degree,
}

/// Postfix expression.
@immutable
final class Postfix extends Expr {
  /// Creates a postfix expression.
  const Postfix(this.op, this.operand, {super.source});

  /// The operator.
  final PostfixOp op;

  /// The operand.
  final Expr operand;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Postfix && other.op == op && other.operand == operand);

  @override
  int get hashCode => Object.hash(op, operand);

  @override
  String toString() => 'Postfix($op, $operand)';
}

/// Percent special form: `a + b% = a·(1 + b/100)`.
///
/// [op] is [BinaryOp.add] or [BinaryOp.sub], [base] is `a`, [percent]
/// is `b` (the operand of `%`).
@immutable
final class PercentOf extends Expr {
  /// Creates a percent special form.
  const PercentOf(this.op, this.base, this.percent, {super.source});

  /// `+` or `−`.
  final BinaryOp op;

  /// Base `a`.
  final Expr base;

  /// Percent value `b`.
  final Expr percent;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PercentOf &&
          other.op == op &&
          other.base == base &&
          other.percent == percent);

  @override
  int get hashCode => Object.hash(op, base, percent);

  @override
  String toString() => 'PercentOf($op, $base, $percent)';
}

/// Function call.
///
/// [function] is a builtin (`sin`, `log_base`, `nCr`, …) or a user
/// function.
@immutable
final class Call extends Expr {
  /// Creates a call.
  Call(this.function, List<Expr> args, {super.source})
    : args = List.unmodifiable(args);

  /// The called function.
  final FunctionRef function;

  /// Arguments (length = arity).
  final List<Expr> args;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Call ||
        other.function != function ||
        other.args.length != args.length) {
      return false;
    }
    for (var i = 0; i < args.length; i++) {
      if (other.args[i] != args[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(function, Object.hashAll(args));

  @override
  String toString() => 'Call($function, $args)';
}

/// Root: [index] (`null` = square root) and [radicand].
@immutable
final class RootExpr extends Expr {
  /// Creates a root.
  const RootExpr(this.index, this.radicand, {super.source});

  /// Root exponent (`null` = 2).
  final Expr? index;

  /// Radicand.
  final Expr radicand;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RootExpr && other.index == index && other.radicand == radicand);

  @override
  int get hashCode => Object.hash(index, radicand);

  @override
  String toString() => 'RootExpr($index, $radicand)';
}

/// Statement: expression or definition.
sealed class Statement {
  const Statement();
}

/// Plain expression.
@immutable
final class ExprStatement extends Statement {
  /// Creates an expression statement.
  const ExprStatement(this.expr);

  /// The expression.
  final Expr expr;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ExprStatement && other.expr == expr);

  @override
  int get hashCode => expr.hashCode;

  @override
  String toString() => 'ExprStatement($expr)';
}

/// Variable definition (`a ≔ …`).
@immutable
final class VarDefinition extends Statement {
  /// Creates a variable definition.
  const VarDefinition(this.name, this.body);

  /// The variable name.
  final String name;

  /// The defining expression.
  final Expr body;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VarDefinition && other.name == name && other.body == body);

  @override
  int get hashCode => Object.hash(name, body);

  @override
  String toString() => 'VarDefinition($name, $body)';
}

/// Function definition (`f(x) ≔ …`, MVP: the parameter is always `x`).
@immutable
final class FuncDefinition extends Statement {
  /// Creates a function definition.
  const FuncDefinition(this.name, this.param, this.body);

  /// The function name.
  final String name;

  /// The parameter name (always `'x'` in the MVP).
  final String param;

  /// The body.
  final Expr body;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FuncDefinition &&
          other.name == name &&
          other.param == param &&
          other.body == body);

  @override
  String toString() => 'FuncDefinition($name, $param, $body)';

  @override
  int get hashCode => Object.hash(name, param, body);
}
