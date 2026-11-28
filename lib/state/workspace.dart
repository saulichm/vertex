import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import 'definitions.dart';
import 'persistence.dart';

/// Maximum number of graph functions visible at once (concept 8.1).
const maxVisibleFunctions = 10;

/// A definition to write, see [WorkspaceNotifier.define].
sealed class NewDefinition {
  const NewDefinition();
}

/// Variable [name]: its [source] row and the [value] it evaluated to
/// (a variable is a snapshot).
final class NewVariable extends NewDefinition {
  const NewVariable({
    required this.name,
    required this.source,
    required this.value,
  });

  final String name;
  final MathRow source;
  final Value value;
}

/// Function with [body]. Without a [name] it gets the next free one
/// ([funcProposalOrder]).
final class NewFunction extends NewDefinition {
  const NewFunction({this.name, required this.body});

  final String? name;
  final MathRow body;
}

/// Outcome of [WorkspaceNotifier.define].
sealed class DefineResult {
  const DefineResult();
}

/// The definition was written under [name].
final class Defined extends DefineResult {
  const Defined({
    required this.name,
    this.replacedVariable,
    this.replacedFunction,
  });

  final String name;

  /// Definition that [name] had before (at most one of the two; both
  /// `null` for a new name). Undo restores it
  /// ([WorkspaceNotifier.restoreDefinition]).
  final VariableDef? replacedVariable;
  final FunctionDef? replacedFunction;

  /// `true` if an existing definition was replaced.
  bool get replaced => replacedVariable != null || replacedFunction != null;
}

/// Nothing was written: the definition breaks a rule ([error], a cycle).
final class DefinitionRejected extends DefineResult {
  const DefinitionRejected(this.error);

  final MathError error;
}

/// Nothing was written: a function without a name found all names in
/// use. A new function never takes the name of an existing definition.
final class NoFreeName extends DefineResult {
  const NoFreeName();
}

/// Manages the workspace (concept 6.8, 11.3).
///
/// A name is either a variable or a function: redefining it with the
/// other type replaces the old definition (with undo via snackbar).
/// Starts with the loaded values ([initialWorkspaceProvider]).
final class WorkspaceNotifier extends Notifier<Workspace> {
  @override
  Workspace build() => ref.watch(initialWorkspaceProvider);

  /// Writes [definition]: the one way the app creates or replaces a
  /// definition (commit in the calculator, library detail, graph editor,
  /// "store as", "Graph ▸", duplicate). The rules that all of them share
  /// live here:
  ///
  /// - a function without a name gets the next free one, and none if
  ///   all are in use ([NoFreeName]);
  /// - a function that would call itself, directly or through other
  ///   functions, is not written ([DefinitionRejected]).
  ///
  /// Whether the body is a valid expression is the caller's business:
  /// it evaluates the input and shows the error where it was typed.
  DefineResult define(NewDefinition definition, {DateTime? now}) {
    switch (definition) {
      case NewVariable(:final name, :final source, :final value):
        final previous = defineVariable(name, source, value, now: now);
        return Defined(
          name: name,
          replacedVariable: previous.variable,
          replacedFunction: previous.function,
        );
      case NewFunction(:final body):
        final name = definition.name ?? firstFreeName(state, funcProposalOrder);
        if (name == null) return const NoFreeName();
        final cycle = Dependencies.checkAcyclic(state, name, body);
        if (cycle != null) return DefinitionRejected(cycle);
        final previous = defineFunction(name, body, now: now);
        return Defined(
          name: name,
          replacedVariable: previous.variable,
          replacedFunction: previous.function,
        );
    }
  }

  /// Creates the variable [name] (snapshot of [value]) without the
  /// rules of [define]; the app writes through [define].
  ///
  /// Returns the displaced definition (variable or function with the
  /// same name) or `null` for a new one.
  @visibleForTesting
  ({VariableDef? variable, FunctionDef? function}) defineVariable(
    String name,
    MathRow source,
    Value value, {
    DateTime? now,
  }) {
    final previous = (
      variable: state.variables[name],
      function: state.functions[name],
    );
    final time = now ?? DateTime.now();
    final variables = Map<String, VariableDef>.of(state.variables);
    final functions = Map<String, FunctionDef>.of(state.functions);
    functions.remove(name);
    variables[name] = VariableDef(
      name: name,
      source: source,
      value: value,
      updatedAt: time,
    );
    state = Workspace(
      variables: variables,
      functions: functions,
      revision: state.revision + 1,
    );
    return previous;
  }

  /// Creates the function [name] with [body] without the rules of
  /// [define]; the app writes through [define].
  ///
  /// Keeps color index and visibility when overwriting; otherwise the
  /// next free palette slot is assigned cyclically and the function is
  /// only visible if fewer than [maxVisibleFunctions] are visible
  /// (concept 8.1). Returns the displaced definition.
  @visibleForTesting
  ({VariableDef? variable, FunctionDef? function}) defineFunction(
    String name,
    MathRow body, {
    DateTime? now,
  }) {
    final previous = (
      variable: state.variables[name],
      function: state.functions[name],
    );
    final time = now ?? DateTime.now();
    final colorIndex =
        previous.function?.colorIndex ?? _nextColorIndex(state.functions);
    final createdAt = previous.function?.createdAt ?? time;
    final visible = previous.function?.visible ?? _hasVisibleSlot(name);
    final variables = Map<String, VariableDef>.of(state.variables);
    final functions = Map<String, FunctionDef>.of(state.functions);
    variables.remove(name);
    functions[name] = FunctionDef(
      name: name,
      body: body,
      colorIndex: colorIndex,
      visible: visible,
      createdAt: createdAt,
      updatedAt: time,
    );
    state = Workspace(
      variables: variables,
      functions: functions,
      revision: state.revision + 1,
    );
    return previous;
  }

  /// Restores [previous] under [name] (undo of an overwrite).
  ///
  /// A visible function is restored hidden if no visibility slot is free
  /// ([maxVisibleFunctions]).
  ///
  /// Returns `false` and changes nothing if restoring [function] would
  /// close a cycle with a function defined in the meantime (commit
  /// rejects cycles, so undo must not create one either).
  bool restoreDefinition(
    String name, {
    VariableDef? variable,
    FunctionDef? function,
  }) {
    if (function != null &&
        Dependencies.findCycle(state, name, function.body) != null) {
      return false;
    }
    final variables = Map<String, VariableDef>.of(state.variables);
    final functions = Map<String, FunctionDef>.of(state.functions);
    variables.remove(name);
    functions.remove(name);
    if (variable != null) variables[name] = variable;
    if (function != null) {
      functions[name] = function.visible && !_hasVisibleSlot(name, functions)
          ? function.copyWith(visible: false)
          : function;
    }
    state = Workspace(
      variables: variables,
      functions: functions,
      revision: state.revision + 1,
    );
    return true;
  }

  /// Deletes [name] (variable or function). No effect without a match.
  void deleteName(String name) {
    if (!state.variables.containsKey(name) &&
        !state.functions.containsKey(name)) {
      return;
    }
    final variables = Map<String, VariableDef>.of(state.variables);
    final functions = Map<String, FunctionDef>.of(state.functions);
    variables.remove(name);
    functions.remove(name);
    state = Workspace(
      variables: variables,
      functions: functions,
      revision: state.revision + 1,
    );
  }

  /// Toggles the graph visibility of [name] (concept 5.3).
  ///
  /// Returns `false` and changes nothing if [name] is unknown or showing
  /// it would exceed [maxVisibleFunctions].
  bool toggleVisible(String name) {
    final def = state.functions[name];
    if (def == null) return false;
    if (!def.visible && !_hasVisibleSlot(name)) return false;
    final functions = Map<String, FunctionDef>.of(state.functions);
    functions[name] = def.copyWith(visible: !def.visible);
    state = Workspace(
      variables: state.variables,
      functions: functions,
      revision: state.revision + 1,
    );
    return true;
  }

  /// `true` if, besides [exclude], fewer than [maxVisibleFunctions]
  /// functions in [functions] (default: the current state) are visible.
  bool _hasVisibleSlot(String exclude, [Map<String, FunctionDef>? functions]) {
    var count = 0;
    for (final entry in (functions ?? state.functions).entries) {
      if (entry.key != exclude && entry.value.visible) count++;
    }
    return count < maxVisibleFunctions;
  }

  /// Empties the workspace (reset, concept 5.5).
  void clear() {
    state = Workspace(revision: state.revision + 1);
  }

  /// The three most recently defined variables (concept 6.3, deck "Var").
  List<String> recentVariables() {
    final defs = state.variables.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return [for (final def in defs.take(3)) def.name];
  }
}

/// Next palette slot: one after the highest, cyclic (0–5).
int _nextColorIndex(Map<String, FunctionDef> functions) {
  if (functions.isEmpty) return 0;
  var max = 0;
  for (final def in functions.values) {
    if (def.colorIndex > max) max = def.colorIndex;
  }
  return (max + 1) % 6;
}

/// Current workspace.
final workspaceProvider = NotifierProvider<WorkspaceNotifier, Workspace>(
  WorkspaceNotifier.new,
);

/// Evaluation environment derived from [workspaceProvider].
///
/// Riverpod caches per workspace revision; bodies are parsed in the
/// process (late binding, concept 6.8, 10.9).
final environmentProvider = Provider<Environment>(
  (ref) => environmentOf(ref.watch(workspaceProvider)),
);
