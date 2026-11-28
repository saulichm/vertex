import 'package:vertex_math/vertex_math.dart';

import '../../l10n/src/app_localizations.dart';

/// Localized error message for [error] (concept 10.6).
///
/// The math package provides type and parameters; the texts live here.
/// Function IDs appear the way they look in the expression (`√` instead
/// of `sqrt`, see [_fnLabel]).
String errorMessage(AppLocalizations l10n, MathError error) =>
    _domainReason(l10n, error) ??
    _message(l10n, switch (error) {
      DomainError(:final at, :final fn) => DomainError(
        at: at,
        fn: _fnLabel(fn),
      ),
      UndefinedError(:final at, :final fn, :final arg) => UndefinedError(
        at: at,
        fn: _fnLabel(fn),
        arg: arg,
      ),
      InvalidArgument(:final at, :final fn, :final reason) => InvalidArgument(
        at: at,
        fn: _fnLabel(fn),
        reason: reason,
      ),
      _ => error,
    });

/// Says why a function is not defined where the function allows only
/// one reason; `null` for every other error (generic text).
String? _domainReason(AppLocalizations l10n, MathError error) {
  if (error is! DomainError) return null;
  return switch (error.fn) {
    // Real numbers only: an even root of a negative number.
    'sqrt' || 'root' => l10n.errDomainRoot(_fnLabel(error.fn)),
    'ln' => l10n.errDomainPositive(_fnLabel(error.fn)),
    'log' => l10n.errDomainLog(_fnLabel(error.fn)),
    'asin' || 'acos' => l10n.errDomainUnit(_fnLabel(error.fn)),
    _ => null,
  };
}

/// Display name of a function ID: roots as a symbol, `log_base` as
/// `log`, otherwise the registry name.
String _fnLabel(String fn) => switch (fn) {
  'sqrt' => '√',
  'root' => 'ⁿ√',
  _ => Builtins.byId[fn]?.displayName ?? fn,
};

String _message(AppLocalizations l10n, MathError error) => switch (error) {
  IncompleteExpression() => l10n.errIncomplete,
  UnexpectedToken(:final found) =>
    found == null ? l10n.errUnexpected : l10n.errUnexpectedFound(found),
  InvalidDefinition(:final reason) => switch (reason) {
    'param' => l10n.errDefParam,
    'body' => l10n.errDefBody,
    _ => l10n.errDefLhs,
  },
  DivisionByZero() => l10n.errDivZero,
  DomainError(:final fn) => l10n.errDomain(fn),
  UndefinedError(:final fn, :final arg) => l10n.errUndefined(fn, arg),
  OverflowError() => l10n.errOverflow,
  UnknownName(:final name) => l10n.errUnknown(name),
  FunctionWithoutCall(:final name) => l10n.errFuncCall(name),
  CircularDefinition(:final chain) => l10n.errCircular(chain.join(' → ')),
  InvalidArgument(:final fn, :final reason) => switch (reason) {
    'arity' => l10n.errArity(fn),
    'integer' => l10n.errInteger(fn),
    'range' => l10n.errRange(fn),
    'nonzero' => l10n.errNonzero(fn),
    'base' => l10n.errBase(fn),
    'order' => l10n.errOrder(fn),
    _ => l10n.errArgOther(fn),
  },
  ReservedName(:final name) => l10n.errReserved(name),
  RecursionTooDeep() => l10n.errRecursion,
  InputTooLong() => l10n.errInputTooLong,
};
