import 'package:meta/meta.dart';

import 'path.dart';

/// Mathematical error with an optional editor position.
///
/// Message texts live in the app l10n, not here; the package only
/// provides type and parameters (concept 10.6).
@immutable
sealed class MathError {
  const MathError({this.at});

  /// Editor position of the error, if known.
  final EditorPath? at;
}

// ---------------------------------------------------------------- Parse ---

/// Incomplete expression: empty slot, open operator, empty input.
@immutable
final class IncompleteExpression extends MathError {
  /// Creates the error.
  const IncompleteExpression({super.at});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IncompleteExpression && other.at == at);

  @override
  int get hashCode => Object.hash(IncompleteExpression, at);

  @override
  String toString() => 'IncompleteExpression(at: $at)';
}

/// Unexpected token in the token stream.
@immutable
final class UnexpectedToken extends MathError {
  /// Creates the error ([found] describes the token, if known).
  const UnexpectedToken({super.at, this.found});

  /// Description of the unexpected token (e.g. a character from linear text).
  final String? found;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UnexpectedToken && other.at == at && other.found == found);

  @override
  int get hashCode => Object.hash(UnexpectedToken, at, found);

  @override
  String toString() => 'UnexpectedToken(at: $at, found: $found)';
}

/// Invalid definition: [reason] is `'lhs'`, `'param'` or `'body'`.
///
/// `'lhs'`: the left side is not a name / not `f(x)`.
/// `'param'`: the parameter is not named `x`.
/// `'body'`: the body contains reserved names.
@immutable
final class InvalidDefinition extends MathError {
  /// Creates the error.
  const InvalidDefinition({super.at, required this.reason});

  /// Reason: `'lhs'`, `'param'` or `'body'`.
  final String reason;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InvalidDefinition && other.at == at && other.reason == reason);

  @override
  int get hashCode => Object.hash(InvalidDefinition, at, reason);

  @override
  String toString() => 'InvalidDefinition(at: $at, reason: $reason)';
}

// --------------------------------------------------------------- evaluation ---

/// Division by zero.
@immutable
final class DivisionByZero extends MathError {
  /// Creates the error.
  const DivisionByZero({super.at});

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is DivisionByZero && other.at == at);

  @override
  int get hashCode => Object.hash(DivisionByZero, at);

  @override
  String toString() => 'DivisionByZero(at: $at)';
}

/// Domain violated, e.g. `ln(0)`, `√(−1)`, `asin(2)`.
///
/// [fn] is the display ID of the function (`'ln'`, `'sqrt'`, `'asin'`, …).
@immutable
final class DomainError extends MathError {
  /// Creates the error.
  const DomainError({super.at, required this.fn});

  /// Affected function.
  final String fn;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DomainError && other.at == at && other.fn == fn);

  @override
  int get hashCode => Object.hash(DomainError, at, fn);

  @override
  String toString() => 'DomainError(at: $at, fn: $fn)';
}

/// Not defined at this point, e.g. `tan(90°)`.
///
/// [arg] is the display form of the argument (e.g. `'90°'`).
@immutable
final class UndefinedError extends MathError {
  /// Creates the error.
  const UndefinedError({super.at, required this.fn, required this.arg});

  /// Affected function.
  final String fn;

  /// Display form of the argument.
  final String arg;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UndefinedError &&
          other.at == at &&
          other.fn == fn &&
          other.arg == arg);

  @override
  int get hashCode => Object.hash(UndefinedError, at, fn, arg);

  @override
  String toString() => 'UndefinedError(at: $at, fn: $fn, arg: $arg)';
}

/// Number too large: above 1e308 or beyond the BigInt limits.
@immutable
final class OverflowError extends MathError {
  /// Creates the error.
  const OverflowError({super.at});

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is OverflowError && other.at == at);

  @override
  int get hashCode => Object.hash(OverflowError, at);

  @override
  String toString() => 'OverflowError(at: $at)';
}

/// Name is not defined ([name], e.g. the variable `a`).
@immutable
final class UnknownName extends MathError {
  /// Creates the error.
  const UnknownName({super.at, required this.name});

  /// The unknown name.
  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UnknownName && other.at == at && other.name == name);

  @override
  int get hashCode => Object.hash(UnknownName, at, name);

  @override
  String toString() => 'UnknownName(at: $at, name: $name)';
}

/// Name is a function but was used without a call (`f` instead of `f(2)`).
@immutable
final class FunctionWithoutCall extends MathError {
  /// Creates the error.
  const FunctionWithoutCall({super.at, required this.name});

  /// The function name.
  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FunctionWithoutCall && other.at == at && other.name == name);

  @override
  int get hashCode => Object.hash(FunctionWithoutCall, at, name);

  @override
  String toString() => 'FunctionWithoutCall(at: $at, name: $name)';
}

/// Circular definition, e.g. `f → g → f` ([chain]).
@immutable
final class CircularDefinition extends MathError {
  /// Creates the error.
  CircularDefinition({super.at, required List<String> chain})
    : chain = List.unmodifiable(chain);

  /// The names involved, in the order of the chain.
  final List<String> chain;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CircularDefinition || other.at != at) return false;
    if (other.chain.length != chain.length) return false;
    for (var i = 0; i < chain.length; i++) {
      if (other.chain[i] != chain[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(CircularDefinition, at, Object.hashAll(chain));

  @override
  String toString() => 'CircularDefinition(at: $at, chain: $chain)';
}

/// Invalid argument: [fn] with the reason [reason].
///
/// Reasons: `'arity'` (wrong number of arguments), `'integer'`,
/// `'range'`, `'nonzero'`, `'base'`, `'order'` (k > n for nCr/nPr).
@immutable
final class InvalidArgument extends MathError {
  /// Creates the error.
  const InvalidArgument({super.at, required this.fn, required this.reason});

  /// Affected function (`'!'`, `'nCr'`, …).
  final String fn;

  /// Reason (see the class documentation).
  final String reason;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InvalidArgument &&
          other.at == at &&
          other.fn == fn &&
          other.reason == reason);

  @override
  int get hashCode => Object.hash(InvalidArgument, at, fn, reason);

  @override
  String toString() => 'InvalidArgument(at: $at, fn: $fn, reason: $reason)';
}

/// Reserved name in a definition (`e`, `x`, `t`, `i`; see `reservedNames`).
@immutable
final class ReservedName extends MathError {
  /// Creates the error.
  const ReservedName({super.at, required this.name});

  /// The reserved name.
  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReservedName && other.at == at && other.name == name);

  @override
  int get hashCode => Object.hash(ReservedName, at, name);

  @override
  String toString() => 'ReservedName(at: $at, name: $name)';
}

/// Expression nested too deeply (protection against stack overflow).
@immutable
final class RecursionTooDeep extends MathError {
  /// Creates the error.
  const RecursionTooDeep({super.at});

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is RecursionTooDeep && other.at == at);

  @override
  int get hashCode => Object.hash(RecursionTooDeep, at);

  @override
  String toString() => 'RecursionTooDeep(at: $at)';
}

/// Input too long: linear text beyond the character or token limit
/// (protection against runaway work on untrusted input).
@immutable
final class InputTooLong extends MathError {
  /// Creates the error.
  const InputTooLong({super.at});

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is InputTooLong && other.at == at);

  @override
  int get hashCode => Object.hash(InputTooLong, at);

  @override
  String toString() => 'InputTooLong(at: $at)';
}
