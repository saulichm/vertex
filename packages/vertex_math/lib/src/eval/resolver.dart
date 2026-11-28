import '../foundation/function_ref.dart';

import 'package:meta/meta.dart';

import '../foundation/chars.dart';
import '../foundation/errors.dart';
import '../foundation/result.dart';
import '../syntax/ast.dart';
import 'environment.dart';

/// Reserved variable names in the MVP (concept 6.8): the single
/// definition, also used for definition names in the workspace.
///
/// `x` is the free variable, `e` the constant, `t`/`i` are reserved for
/// 1.x (implicit graphs, parameters, complex numbers).
const Set<String> reservedNames = {'e', 'x', 't', 'i'};

/// Checks a definition name (variable or function): one lowercase
/// letter that is not reserved.
///
/// Returns `null` on success, otherwise the error: [InvalidDefinition]
/// for malformed names, [ReservedName] for reserved names.
MathError? checkDefinitionName(String name) {
  if (!isLowerChar(name)) return const InvalidDefinition(reason: 'lhs');
  if (reservedNames.contains(name)) return ReservedName(name: name);
  return null;
}

/// Resolved statement: statement plus free variables and dependencies.
@immutable
final class ResolvedStatement {
  /// Creates a resolved statement.
  ResolvedStatement({
    required this.statement,
    Set<String>? freeVariables,
    Set<String>? variableDeps,
    Set<String>? functionDeps,
  }) : freeVariables = freeVariables == null
           ? const {}
           : Set.unmodifiable(freeVariables),
       variableDeps = variableDeps == null
           ? const {}
           : Set.unmodifiable(variableDeps),
       functionDeps = functionDeps == null
           ? const {}
           : Set.unmodifiable(functionDeps);

  /// The statement.
  final Statement statement;

  /// Free variables (at most `{'x'}` in the MVP).
  final Set<String> freeVariables;

  /// Variable names used.
  final Set<String> variableDeps;

  /// User functions used.
  final Set<String> functionDeps;

  /// `true` for expressions with a free `x` (function of x).
  bool get isFunctionOfX =>
      statement is ExprStatement && freeVariables.contains('x');
}

/// Name resolution: binds names to the environment, collects free
/// variables and dependencies (concept 10.2).
abstract final class Resolver {
  /// Resolves [statement] against [env].
  static Result<ResolvedStatement, MathError> resolve(
    Statement statement,
    Environment env,
  ) {
    try {
      final r = _Resolver(env);
      switch (statement) {
        case ExprStatement(:final expr):
          r.walk(expr);
        case VarDefinition(:final name, :final body):
          _checkDefName(name);
          r.walk(body);
        case FuncDefinition(:final name, :final param, :final body):
          _checkDefName(name);
          if (param != 'x') {
            throw _ResolveError(const InvalidDefinition(reason: 'param'));
          }
          r.walk(body);
      }
      return Ok(
        ResolvedStatement(
          statement: statement,
          freeVariables: r.free,
          variableDeps: r.vars,
          functionDeps: r.funcs,
        ),
      );
    } on _ResolveError catch (e) {
      return Err(e.error);
    }
  }

  static void _checkDefName(String name) {
    final error = checkDefinitionName(name);
    if (error != null) throw _ResolveError(error);
  }
}

/// Internal resolution error (control flow, converted into a [MathError] at once).
class _ResolveError implements Exception {
  _ResolveError(this.error);

  /// The error.
  final MathError error;
}

class _Resolver {
  _Resolver(this.env);

  final Environment env;
  final Set<String> free = {};
  final Set<String> vars = {};
  final Set<String> funcs = {};

  /// Nesting limit. The parser bounds real nesting at 256 levels, and
  /// user function bodies are resolved separately, so only degenerate
  /// input (thousands of stacked postfix operators) gets here. Evaluator
  /// and compiler recurse along this depth, so it must stay well below
  /// the stack size.
  static const int maxDepth = 1000;

  /// Walks [root] with an explicit stack: expressions of any length
  /// (long flat sums) must not overflow the call stack.
  void walk(Expr root) {
    final pending = <(Expr, int)>[(root, 0)];
    while (pending.isNotEmpty) {
      final (e, depth) = pending.removeLast();
      if (depth > maxDepth) {
        throw _ResolveError(RecursionTooDeep(at: e.source));
      }
      switch (e) {
        case NumberLit() || ConstRef() || AnsRef() || ValueLit():
          break;
        case VarRef(:final name, :final source):
          if (name == 'x') {
            free.add('x');
          } else if (env.variables.containsKey(name)) {
            vars.add(name);
          } else if (env.functions.containsKey(name)) {
            throw _ResolveError(FunctionWithoutCall(at: source, name: name));
          } else {
            throw _ResolveError(UnknownName(at: source, name: name));
          }
        case Unary(:final operand):
          pending.add((operand, depth + 1));
        case Binary(:final left, :final right):
          // Pushed right first so that the left operand is visited (and
          // reports its error) first. The left spine of a chain does not
          // count as nesting (the evaluator walks it iteratively).
          pending.add((right, depth + 1));
          pending.add((left, depth));
        case Postfix(:final operand):
          pending.add((operand, depth + 1));
        case PercentOf(:final base, :final percent):
          pending.add((percent, depth + 1));
          pending.add((base, depth + 1));
        case Call(:final function, :final args, :final source):
          if (function case UserFunctionRef(:final name)) {
            if (!env.functions.containsKey(name)) {
              throw _ResolveError(UnknownName(at: source, name: name));
            }
            funcs.add(name);
          }
          for (final arg in args.reversed) {
            pending.add((arg, depth + 1));
          }
        case RootExpr(:final index, :final radicand):
          pending.add((radicand, depth + 1));
          if (index != null) pending.add((index, depth + 1));
      }
    }
  }
}
