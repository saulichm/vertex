import 'dart:math';

import 'package:meta/meta.dart';

import '../number/value.dart';
import '../syntax/ast.dart';

/// Angle mode (the only global state in the MVP).
enum AngleMode {
  /// Degrees.
  deg,

  /// Radians.
  rad,
}

/// Resolved user function: name, parameter and body.
@immutable
final class ResolvedFunction {
  /// Creates a resolved function.
  const ResolvedFunction({
    required this.name,
    required this.param,
    required this.body,
  });

  /// Function name.
  final String name;

  /// Parameter name (always `'x'` in the MVP).
  final String param;

  /// Body expression.
  final Expr body;
}

/// Evaluation environment: variable values and function definitions.
@immutable
final class Environment {
  /// Creates an environment.
  Environment({
    Map<String, Value>? variables,
    Map<String, ResolvedFunction>? functions,
  }) : variables = variables == null ? const {} : Map.unmodifiable(variables),
       functions = functions == null ? const {} : Map.unmodifiable(functions);

  /// Empty environment.
  static final Environment empty = Environment();

  /// Variable values (snapshots).
  final Map<String, Value> variables;

  /// Function definitions.
  final Map<String, ResolvedFunction> functions;
}

/// Evaluation context: angle mode, environment, `ans` and randomness.
final class EvalContext {
  /// Creates a context (`ans` starts at 0).
  EvalContext({
    required this.angleMode,
    Environment? env,
    Value? ans,
    Random? random,
  }) : env = env ?? Environment.empty,
       ans = ans ?? RationalValue.fromInt(0),
       random = random ?? Random();

  /// Angle mode.
  final AngleMode angleMode;

  /// Environment.
  final Environment env;

  /// Last result.
  final Value ans;

  /// Random number generator (for `rand`, can be seeded in tests).
  final Random random;
}
