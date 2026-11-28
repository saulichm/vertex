import '../editor/nodes.dart';
import '../editor/tokenize.dart';
import '../eval/environment.dart';
import '../eval/evaluator.dart';
import '../eval/resolver.dart';
import '../foundation/errors.dart';
import '../foundation/function_ref.dart';
import '../foundation/result.dart';
import '../number/value.dart';
import '../syntax/ast.dart';
import '../syntax/parser.dart';

/// Result of evaluating the input (shared by preview and commit).
final class InputEvaluation {
  const InputEvaluation({
    this.empty = false,
    this.singleValue = false,
    this.statement,
    this.resolved,
    this.value,
    this.error,
    this.bodyRow,
  });

  /// `true` for an empty input.
  final bool empty;

  /// `true` if the input is just a value (number or chip).
  final bool singleValue;

  /// Parsed statement (`null` on a tokenizer/parser error).
  final Statement? statement;

  /// Resolved statement (`null` on an earlier error).
  final ResolvedStatement? resolved;

  /// Value for calculations and variable definitions.
  final Value? value;

  /// First error (tokenizer → parser → resolver → evaluator).
  final MathError? error;

  /// Body row for definitions (source for the workspace).
  final MathRow? bodyRow;

  /// `true` on success (no error, no special case).
  bool get ok => !empty && error == null;
}

/// Parses and evaluates [row] (concept 10.2, synchronous, no debounce).
///
/// Errors are not thrown but returned in [InputEvaluation.error].
/// Function bodies are not resolved (late binding); the pipeline
/// rejects reserved names in definition bodies as [InvalidDefinition]
/// (`reason: 'body'`), as well as a free `x` in variable definitions.
InputEvaluation evaluateEditorInput({
  required MathRow row,
  required Environment env,
  required Value ans,
  required AngleMode angleMode,
  Set<String>? userFunctions,
}) {
  if (row.nodes.isEmpty) return const InputEvaluation(empty: true);
  final singleValue = _isSingleValue(row);
  final parsed = tokenizeRow(row).flatMap(
    (tokens) => Parser.parse(
      tokens,
      userFunctions: userFunctions ?? env.functions.keys.toSet(),
    ),
  );
  final Statement statement;
  switch (parsed) {
    case Err(:final error):
      return InputEvaluation(singleValue: singleValue, error: error);
    case Ok(:final value):
      statement = value;
  }
  if (statement is VarDefinition || statement is FuncDefinition) {
    final bodyError = _definitionBodyError(statement);
    if (bodyError != null) {
      return InputEvaluation(
        singleValue: singleValue,
        statement: statement,
        error: bodyError,
      );
    }
  }
  if (statement is FuncDefinition) {
    // No resolution (late binding); only the name is checked.
    final nameError = checkDefinitionName(statement.name);
    if (nameError != null) {
      return InputEvaluation(
        singleValue: singleValue,
        statement: statement,
        error: nameError,
      );
    }
    return InputEvaluation(
      singleValue: singleValue,
      statement: statement,
      bodyRow: _definitionBodyRow(row),
    );
  }
  // From here on: ExprStatement or VarDefinition (FuncDefinition returns above).
  final ResolvedStatement ok;
  switch (Resolver.resolve(statement, env)) {
    case Err(:final error):
      return InputEvaluation(
        singleValue: singleValue,
        statement: statement,
        error: error,
      );
    case Ok(:final value):
      ok = value;
  }
  if (statement is ExprStatement) {
    if (ok.isFunctionOfX) {
      return InputEvaluation(
        singleValue: singleValue,
        statement: statement,
        resolved: ok,
      );
    }
    return _withValue(
      row,
      statement,
      ok,
      statement.expr,
      env,
      ans,
      angleMode,
      singleValue,
      null,
    );
  }
  final def = statement as VarDefinition;
  if (ok.freeVariables.contains('x')) {
    return InputEvaluation(
      singleValue: singleValue,
      statement: statement,
      resolved: ok,
      error: const InvalidDefinition(reason: 'body'),
    );
  }
  return _withValue(
    row,
    statement,
    ok,
    def.body,
    env,
    ans,
    angleMode,
    singleValue,
    _definitionBodyRow(row),
  );
}

/// Evaluates [body] and wraps value or error.
InputEvaluation _withValue(
  MathRow row,
  Statement statement,
  ResolvedStatement ok,
  Expr body,
  Environment env,
  Value ans,
  AngleMode angleMode,
  bool singleValue,
  MathRow? bodyRow,
) {
  final result = Evaluator.evaluate(
    body,
    EvalContext(angleMode: angleMode, env: env, ans: ans),
  );
  return switch (result) {
    Err(:final error) => InputEvaluation(
      singleValue: singleValue,
      statement: statement,
      resolved: ok,
      error: error,
    ),
    Ok(:final value) => InputEvaluation(
      singleValue: singleValue,
      statement: statement,
      resolved: ok,
      value: value,
      bodyRow: bodyRow,
    ),
  };
}

/// Body row of a definition (head cut off).
///
/// Heads: `[name, ≔]` or `[f(x), ≔]`, two nodes each. If the head looks
/// different (impossible after a successful parse), the body is empty.
MathRow _definitionBodyRow(MathRow row) {
  if (row.length >= 2 &&
      row[1] is SymbolNode &&
      (row[1] as SymbolNode).kind == SymbolKind.assign) {
    return MathRow(row.nodes.sublist(2));
  }
  return const MathRow();
}

/// Reserved names in definition bodies (except `x` in functions).
MathError? _definitionBodyError(Statement statement) {
  final Expr body;
  final bool allowX;
  switch (statement) {
    case ExprStatement():
      return null;
    case VarDefinition(body: final b):
      body = b;
      allowX = false;
    case FuncDefinition(body: final b):
      body = b;
      allowX = true;
  }
  if (_hasReservedRef(body, allowX)) {
    return const InvalidDefinition(reason: 'body');
  }
  return null;
}

/// `true` if [expr] contains reserved names (`x` allowed where applicable).
///
/// Walks with an explicit stack so that long flat chains cannot overflow
/// the call stack.
bool _hasReservedRef(Expr expr, bool allowX) {
  final pending = <Expr>[expr];
  while (pending.isNotEmpty) {
    switch (pending.removeLast()) {
      case NumberLit() || ConstRef() || AnsRef() || ValueLit():
        break;
      case VarRef(:final name):
        if (name == 'x') {
          if (!allowX) return true;
        } else if (reservedNames.contains(name)) {
          return true;
        }
      case Unary(:final operand):
        pending.add(operand);
      case Binary(:final left, :final right):
        pending
          ..add(left)
          ..add(right);
      case Postfix(:final operand):
        pending.add(operand);
      case PercentOf(:final base, :final percent):
        pending
          ..add(base)
          ..add(percent);
      case Call(:final function, :final args):
        if (function case UserFunctionRef(:final name)
            when reservedNames.contains(name)) {
          return true;
        }
        pending.addAll(args);
      case RootExpr(:final index, :final radicand):
        if (index != null) pending.add(index);
        pending.add(radicand);
    }
  }
  return false;
}

/// `true` if [row] is just a number or a single chip.
bool _isSingleValue(MathRow row) {
  if (row.nodes.length == 1 && row.nodes.first is ValueChipNode) return true;
  if (row.nodes.isEmpty) return false;
  for (final node in row.nodes) {
    if (node is! CharNode) return false;
    final c = node.char;
    if (c.length != 1) return false;
    final u = c.codeUnitAt(0);
    final digit = u >= 48 && u <= 57;
    if (!digit && c != '.' && c != ',') return false;
  }
  return true;
}
