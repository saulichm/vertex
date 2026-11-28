import 'ast.dart';

/// S-expression of an expression for precedence tests (appendix B.3).
///
/// Forms: number/name directly; `(neg x)`; `(+ a b)`, `(- a b)`,
/// `(* a b)`, `(*i a b)` (implicit), `(/ a b)`, `(÷ a b)`, `(^ a b)`;
/// `(! x)`, `(% x)`, `(° x)`; `(percentOf + a b)`; `(sin x)` …;
/// `(sqrt x)`, `(root n x)`; `(def a x)`; `(defun f x body)`.
String toSExpr(Statement statement) => switch (statement) {
  ExprStatement(:final expr) => _exprSExpr(expr),
  VarDefinition(:final name, :final body) => '(def $name ${_exprSExpr(body)})',
  FuncDefinition(:final name, :final param, :final body) =>
    '(defun $name $param ${_exprSExpr(body)})',
};

String _exprSExpr(Expr e) => switch (e) {
  NumberLit(:final value) => value.toString(),
  ConstRef(:final c) => c == MathConst.pi ? 'pi' : 'e',
  VarRef(:final name) => name,
  AnsRef() => 'ans',
  ValueLit(:final value) => 'chip($value)',
  Unary(op: UnaryOp.neg, :final operand) => '(neg ${_exprSExpr(operand)})',
  Binary(
    :final op,
    :final left,
    :final right,
    :final implicit,
    :final structural,
  ) =>
    _binarySExpr(op, left, right, implicit, structural),
  Postfix(:final op, :final operand) =>
    '(${switch (op) {
      PostfixOp.factorial => '!',
      PostfixOp.percent => '%',
      PostfixOp.degree => '°',
    }} ${_exprSExpr(operand)})',
  PercentOf(:final op, :final base, :final percent) =>
    '(percentOf ${op == BinaryOp.add ? '+' : '-'} '
        '${_exprSExpr(base)} ${_exprSExpr(percent)})',
  Call(:final function, :final args) =>
    '(${function.id} ${args.map(_exprSExpr).join(' ')})',
  RootExpr(:final index, :final radicand) =>
    index == null
        ? '(sqrt ${_exprSExpr(radicand)})'
        : '(root ${_exprSExpr(index)} ${_exprSExpr(radicand)})',
};

String _binarySExpr(
  BinaryOp op,
  Expr left,
  Expr right,
  bool implicit,
  bool structural,
) {
  final sym = switch (op) {
    BinaryOp.add => '+',
    BinaryOp.sub => '-',
    BinaryOp.mul => implicit ? '*i' : '*',
    BinaryOp.div => structural ? '/' : '÷',
    BinaryOp.pow => '^',
  };
  return '($sym ${_exprSExpr(left)} ${_exprSExpr(right)})';
}
