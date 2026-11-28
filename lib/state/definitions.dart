import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import 'history.dart';
import 'settings.dart';
import 'workspace.dart';

/// Allowed definition names: `a`–`z` without reserved ones, alphabetical.
List<String> get allowedDefinitionNames => [
  for (var c = 97; c <= 122; c++)
    if (!reservedDefinitionNames.contains(String.fromCharCode(c)))
      String.fromCharCode(c),
];

/// Suggestion order for variable names (concept 6.8).
const List<String> varProposalOrder = [
  'a',
  'b',
  'c',
  'd',
  'k',
  'm',
  'n',
  'o',
  'p',
  'q',
  'r',
  's',
  'u',
  'v',
  'w',
  'z',
  'f',
  'g',
  'h',
  'j',
  'l',
  'y',
];

/// Suggestion order for function names (concept 6.8).
const List<String> funcProposalOrder = [
  'f',
  'g',
  'h',
  'p',
  'q',
  'r',
  'a',
  'b',
  'c',
  'd',
  'j',
  'k',
  'l',
  'm',
  'n',
  'o',
  's',
  'u',
  'v',
  'w',
  'z',
  'y',
];

/// First free name from [order] (neither variable nor function).
///
/// `null` if all 22 names are taken.
String? firstFreeName(Workspace workspace, List<String> order) {
  for (final name in order) {
    if (!workspace.variables.containsKey(name) &&
        !workspace.functions.containsKey(name)) {
      return name;
    }
  }
  return null;
}

/// Saves [body] as the definition of [name] from an editor that holds
/// only the body (library detail, graph editor; concept 5.3, 6.8).
///
/// Builds a synthetic definition row (`a ≔ …` or `f(x) ≔ …`) and
/// evaluates it like a commit, so validation and semantics are
/// identical (snapshot for variables, late binding for functions), then
/// writes through [WorkspaceNotifier.define]. Returns the error, or
/// `null` on success.
MathError? saveDefinition(
  WidgetRef ref, {
  required String name,
  required bool isFunction,
  required MathRow body,
}) {
  final head = isFunction
      ? MathRow([
          FuncNode(
            function: UserFunctionRef(name),
            args: const [
              MathRow([CharNode('x')]),
            ],
          ),
          const SymbolNode(SymbolKind.assign),
        ])
      : MathRow([CharNode(name), const SymbolNode(SymbolKind.assign)]);
  final row = MathRow([...head.nodes, ...body.nodes]);
  final eval = evaluateEditorInput(
    row: row,
    env: ref.read(environmentProvider),
    ans: ref.read(historyProvider).ans,
    angleMode: ref.read(settingsProvider).angleMode,
  );
  if (eval.error != null) return eval.error;
  final result = ref
      .read(workspaceProvider.notifier)
      .define(
        isFunction
            ? NewFunction(name: name, body: body)
            : NewVariable(name: name, source: body, value: eval.value!),
      );
  return result is DefinitionRejected ? result.error : null;
}
