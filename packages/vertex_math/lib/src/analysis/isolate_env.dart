import '../editor/json.dart';
import '../editor/nodes.dart';
import '../eval/compiler.dart';
import '../eval/environment.dart';
import '../number/value.dart';
import '../syntax/ast.dart';
import '../workspace/definitions.dart';

/// Compiled bodies from JSON data (isolate entry points, concept 10.8).
///
/// Builds environment and closures from serializable data (no closures
/// across the isolate boundary). Broken entries are skipped.
final class IsolateCode {
  const IsolateCode._(this.rows, this.compiled);

  /// Decoded bodies by name (entries with valid JSON only).
  final Map<String, MathRow> rows;

  /// Compiled functions by name (usable entries only).
  final Map<String, CompiledFn> compiled;

  /// Decodes [bodies] (MathRow JSON) and [variables] (Value JSON),
  /// builds the environment and compiles with [angleMode] and [ans].
  static IsolateCode build({
    required Map<String, Map<String, Object?>> bodies,
    required Map<String, Map<String, Object?>> variables,
    required AngleMode angleMode,
    Map<String, Object?>? ans,
  }) {
    final rows = <String, MathRow>{};
    for (final entry in bodies.entries) {
      final row = _decoded(() => EditorJson.rowFromJson(entry.value));
      if (row != null) rows[entry.key] = row;
    }
    final userFunctions = rows.keys.toSet();
    final exprs = <String, Expr>{};
    for (final entry in rows.entries) {
      final expr = parseFunctionBody(entry.value, userFunctions: userFunctions);
      if (expr != null) exprs[entry.key] = expr;
    }
    final values = <String, Value>{};
    for (final entry in variables.entries) {
      // A broken value is left out (late binding: its users are undefined).
      final value = _decoded(() => EditorJson.valueFromJson(entry.value));
      if (value != null) values[entry.key] = value;
    }
    final ansValue = ans == null
        ? null
        : _decoded(() => EditorJson.valueFromJson(ans));
    final env = Environment(
      variables: values,
      functions: {
        for (final entry in exprs.entries)
          entry.key: ResolvedFunction(
            name: entry.key,
            param: 'x',
            body: entry.value,
          ),
      },
    );
    return IsolateCode._(rows, {
      for (final entry in exprs.entries)
        entry.key: Compiler.compile(entry.value, env, angleMode, ans: ansValue),
    });
  }

  /// Result of [decode], `null` for JSON of the wrong shape.
  static T? _decoded<T>(T Function() decode) {
    try {
      return decode();
    } on FormatException {
      return null;
    }
  }
}

/// Runs [analysis] for an entry point that must not throw: its caller
/// awaits a result from another isolate, not an error.
///
/// A [FormatException] (request data of the wrong shape) yields
/// [fallback]. Any other error is a defect of the analysis itself: it
/// is rethrown where assertions are enabled (tests, debug builds) and
/// yields [fallback] in release builds.
T guardedAnalysis<T>(T fallback, T Function() analysis) {
  try {
    return analysis();
  } on FormatException {
    return fallback;
  } catch (error, stack) {
    assert(() {
      Error.throwWithStackTrace(error, stack);
    }());
    return fallback;
  }
}
