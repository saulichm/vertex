import '../foundation/function_ref.dart';

import 'package:meta/meta.dart';

/// Kind of builtin.
enum BuiltinKind {
  /// Normal function (becomes a `Call`).
  function,

  /// Structural (becomes a `RootExpr`): `sqrt`, `root`.
  structural,
}

/// An entry of the builtin registry (concept 10.7): names and shape of
/// a function, without its evaluation.
///
/// New functions are only added through this registry; keypad, linear
/// lexer, renderer, spoken text and l10n labels read from here. The
/// evaluation lives in `BuiltinEval`, keyed by [id].
@immutable
final class BuiltinFunction {
  /// Creates a registry entry.
  const BuiltinFunction({
    required this.id,
    required this.displayName,
    required this.linearName,
    required this.speech,
    required this.arity,
    required this.kind,
    this.angleIn = false,
    this.angleOut = false,
  });

  /// Stable ID (`'sin'`, `'log_base'`, `'nCr'`, …).
  final String id;

  /// Reference to this builtin for nodes, tokens and expressions.
  BuiltinRef get ref => BuiltinRef(id);

  /// Display name for messages.
  final String displayName;

  /// Name in linear text.
  final String linearName;

  /// Spoken name ("sine"), used for key labels and `toSpeech`.
  final String speech;

  /// Arity.
  final int arity;

  /// Function or structural builtin.
  final BuiltinKind kind;

  /// The input is an angle (DEG/RAD is applied).
  final bool angleIn;

  /// The output is an angle.
  final bool angleOut;
}

/// The builtin registry: the single source for function names, arities
/// and evaluation (concept 16.4, rule 9).
abstract final class Builtins {
  /// All builtins.
  static const List<BuiltinFunction> all = [
    BuiltinFunction(
      id: 'sin',
      speech: 'sine',
      displayName: 'sin',
      linearName: 'sin',
      arity: 1,
      kind: BuiltinKind.function,
      angleIn: true,
    ),
    BuiltinFunction(
      id: 'cos',
      speech: 'cosine',
      displayName: 'cos',
      linearName: 'cos',
      arity: 1,
      kind: BuiltinKind.function,
      angleIn: true,
    ),
    BuiltinFunction(
      id: 'tan',
      speech: 'tangent',
      displayName: 'tan',
      linearName: 'tan',
      arity: 1,
      kind: BuiltinKind.function,
      angleIn: true,
    ),
    BuiltinFunction(
      id: 'asin',
      speech: 'arcsine',
      displayName: 'asin',
      linearName: 'asin',
      arity: 1,
      kind: BuiltinKind.function,
      angleOut: true,
    ),
    BuiltinFunction(
      id: 'acos',
      speech: 'arccosine',
      displayName: 'acos',
      linearName: 'acos',
      arity: 1,
      kind: BuiltinKind.function,
      angleOut: true,
    ),
    BuiltinFunction(
      id: 'atan',
      speech: 'arctangent',
      displayName: 'atan',
      linearName: 'atan',
      arity: 1,
      kind: BuiltinKind.function,
      angleOut: true,
    ),
    BuiltinFunction(
      id: 'sinh',
      speech: 'hyperbolic sine',
      displayName: 'sinh',
      linearName: 'sinh',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'cosh',
      speech: 'hyperbolic cosine',
      displayName: 'cosh',
      linearName: 'cosh',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'tanh',
      speech: 'hyperbolic tangent',
      displayName: 'tanh',
      linearName: 'tanh',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'asinh',
      speech: 'inverse hyperbolic sine',
      displayName: 'asinh',
      linearName: 'asinh',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'acosh',
      speech: 'inverse hyperbolic cosine',
      displayName: 'acosh',
      linearName: 'acosh',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'atanh',
      speech: 'inverse hyperbolic tangent',
      displayName: 'atanh',
      linearName: 'atanh',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'ln',
      speech: 'natural logarithm',
      displayName: 'ln',
      linearName: 'ln',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'log',
      speech: 'logarithm',
      displayName: 'log',
      linearName: 'log',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'log_base',
      speech: 'logarithm base',
      displayName: 'log',
      linearName: 'log_b',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'abs',
      speech: 'absolute value',
      displayName: 'abs',
      linearName: 'abs',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'floor',
      speech: 'floor',
      displayName: 'floor',
      linearName: 'floor',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'ceil',
      speech: 'ceiling',
      displayName: 'ceil',
      linearName: 'ceil',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'round',
      speech: 'round',
      displayName: 'round',
      linearName: 'round',
      arity: 1,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'mod',
      speech: 'modulo',
      displayName: 'mod',
      linearName: 'mod',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'div',
      speech: 'integer division',
      displayName: 'div',
      linearName: 'div',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'gcd',
      speech: 'greatest common divisor',
      displayName: 'gcd',
      linearName: 'gcd',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'lcm',
      speech: 'least common multiple',
      displayName: 'lcm',
      linearName: 'lcm',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'min',
      speech: 'minimum',
      displayName: 'min',
      linearName: 'min',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'max',
      speech: 'maximum',
      displayName: 'max',
      linearName: 'max',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'nCr',
      speech: 'n choose r',
      displayName: 'nCr',
      linearName: 'nCr',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'nPr',
      speech: 'n permute r',
      displayName: 'nPr',
      linearName: 'nPr',
      arity: 2,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'rand',
      speech: 'random number',
      displayName: 'rand',
      linearName: 'rand',
      arity: 0,
      kind: BuiltinKind.function,
    ),
    BuiltinFunction(
      id: 'sqrt',
      speech: 'square root',
      displayName: 'sqrt',
      linearName: 'sqrt',
      arity: 1,
      kind: BuiltinKind.structural,
    ),
    BuiltinFunction(
      id: 'root',
      speech: 'nth root',
      displayName: 'root',
      linearName: 'root',
      arity: 2,
      kind: BuiltinKind.structural,
    ),
  ];

  /// By ID.
  static final Map<String, BuiltinFunction> byId = {
    for (final b in all) b.id: b,
  };

  /// By linear name.
  static final Map<String, BuiltinFunction> byLinearName = {
    for (final b in all) b.linearName: b,
  };

  /// Longest linear function name at [pos] in [input], or `null`.
  static String? matchLinearName(String input, int pos) {
    String? best;
    for (final name in byLinearName.keys) {
      if (name.length > input.length - pos) continue;
      var matches = true;
      for (var i = 0; i < name.length; i++) {
        if (input[pos + i] != name[i]) {
          matches = false;
          break;
        }
      }
      if (matches && (best == null || name.length > best.length)) {
        best = name;
      }
    }
    return best;
  }

  /// `true` if [linearName] is a builtin with arity 2.
  static bool isTwoArg(String linearName) =>
      byLinearName[linearName]?.arity == 2;

  /// Builtin for the typed name (any capitalization, concept 6.7).
  ///
  /// An exact match wins (`nCr`), otherwise lowercase (`ncr`).
  static BuiltinFunction? lookupTyped(String run) =>
      byLinearName[run] ?? _byLowerLinearName[run.toLowerCase()];

  static final Map<String, BuiltinFunction> _byLowerLinearName = {
    for (final b in all) b.linearName.toLowerCase(): b,
  };
}
