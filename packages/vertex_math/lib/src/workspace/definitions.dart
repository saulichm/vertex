import '../foundation/function_ref.dart';

import 'package:meta/meta.dart';

import '../editor/nodes.dart';
import '../editor/tokenize.dart';
import '../eval/environment.dart';
import '../eval/resolver.dart';
import '../foundation/chars.dart';
import '../foundation/errors.dart';
import '../foundation/result.dart';
import '../number/value.dart';
import '../syntax/ast.dart';
import '../syntax/parser.dart';

/// Variable definition: name, source as entered and value snapshot
/// (concept 6.8, 11.3).
@immutable
final class VariableDef {
  const VariableDef({
    required this.name,
    required this.source,
    required this.value,
    required this.updatedAt,
  });

  final String name;

  /// Source as entered (for editing).
  final MathRow source;

  /// Value snapshot at the time of definition.
  final Value value;

  final DateTime updatedAt;

  @override
  bool operator ==(Object other) =>
      other is VariableDef &&
      other.name == name &&
      other.source == source &&
      other.value == value &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(name, source, value, updatedAt);
}

/// Function definition: name, parameter, body and presentation
/// (concept 6.8, 11.3).
@immutable
final class FunctionDef {
  const FunctionDef({
    required this.name,
    this.param = 'x',
    required this.body,
    required this.colorIndex,
    this.visible = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String name;

  /// Parameter name (always `'x'` in the MVP).
  final String param;

  /// Body as entered (late binding during evaluation).
  final MathRow body;

  /// Index into the function palette (assigned cyclically).
  final int colorIndex;

  /// Visible in the graph.
  final bool visible;

  final DateTime createdAt;
  final DateTime updatedAt;

  FunctionDef copyWith({
    String? name,
    String? param,
    MathRow? body,
    int? colorIndex,
    bool? visible,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => FunctionDef(
    name: name ?? this.name,
    param: param ?? this.param,
    body: body ?? this.body,
    colorIndex: colorIndex ?? this.colorIndex,
    visible: visible ?? this.visible,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is FunctionDef &&
      other.name == name &&
      other.param == param &&
      other.body == body &&
      other.colorIndex == colorIndex &&
      other.visible == visible &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(name, param, body, colorIndex, visible, createdAt, updatedAt);
}

/// Workspace: variables, functions, revision counter (concept 11.3).
///
/// A name is either a variable or a function (concept 6.8).
@immutable
final class Workspace {
  Workspace({
    Map<String, VariableDef>? variables,
    Map<String, FunctionDef>? functions,
    this.revision = 0,
  }) : variables = variables == null ? const {} : Map.unmodifiable(variables),
       functions = functions == null ? const {} : Map.unmodifiable(functions);

  /// Empty workspace.
  static final Workspace empty = Workspace();

  final Map<String, VariableDef> variables;
  final Map<String, FunctionDef> functions;

  /// Incremented on every change (cache key).
  final int revision;

  @override
  bool operator ==(Object other) =>
      other is Workspace &&
      _mapsEqual(other.variables, variables) &&
      _mapsEqual(other.functions, functions) &&
      other.revision == revision;

  @override
  int get hashCode => Object.hash(
    // Hash the entries, not `MapEntry` identities.
    Object.hashAllUnordered([
      for (final e in variables.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered([
      for (final e in functions.entries) Object.hash(e.key, e.value),
    ]),
    revision,
  );
}

bool _mapsEqual<K, V>(Map<K, V> a, Map<K, V> b) {
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key) || b[key] != a[key]) return false;
  }
  return true;
}

/// Reserved names (concept 6.8): `e` (constant), `x` (free variable),
/// `t`/`i` (reserved for 1.x).
const Set<String> reservedDefinitionNames = reservedNames;

/// Calls [visit] for every node in [row] and, depth first, in its slots.
void _visitNodes(MathRow row, void Function(MathNode node) visit) {
  for (final node in row.nodes) {
    visit(node);
    for (final slot in node.slots) {
      _visitNodes(slot, visit);
    }
  }
}

/// Collects all variable names in [body] (including reserved ones) and
/// the names of the called user functions.
Set<String> collectVariableRefs(MathRow body) {
  final names = <String>{};
  _visitNodes(body, (node) {
    switch (node) {
      case CharNode(:final char) when isLowerChar(char):
        names.add(char);
      case FuncNode(function: UserFunctionRef(:final name)):
        names.add(name);
      default:
        break;
    }
  });
  return names;
}

/// Collects all called user functions in [body].
Set<String> collectFunctionRefs(MathRow body) => {
  for (final function in _collectFunctions(body))
    if (function case UserFunctionRef(:final name)) name,
};

/// Collects the functions of all function nodes in [body].
Set<FunctionRef> _collectFunctions(MathRow body) {
  final functions = <FunctionRef>{};
  _visitNodes(body, (node) {
    if (node is FuncNode) functions.add(node.function);
  });
  return functions;
}

/// Builtins whose argument is an angle (DEG/RAD dependent input).
const Set<String> angleArgumentFunctions = {'sin', 'cos', 'tan'};

/// `true` if [body] contains a trigonometric function
/// ([angleArgumentFunctions]) directly or through called user functions
/// (bodies in [functions]). Graph: in DEG mode the standard range is in
/// degrees (concept 8.2).
bool usesAngleFunctions(
  MathRow body, {
  Map<String, MathRow> functions = const {},
}) {
  final seen = <String>{};
  bool visit(MathRow row) {
    for (final function in _collectFunctions(row)) {
      switch (function) {
        case BuiltinRef(:final id):
          if (angleArgumentFunctions.contains(id)) return true;
        case UserFunctionRef(:final name):
          final callee = functions[name];
          // Cycles are ruled out at commit; [seen] guards anyway.
          if (callee != null && seen.add(name) && visit(callee)) return true;
      }
    }
    return false;
  }

  return visit(body);
}

/// Free names in [body] except `x` (for definition checks).
///
/// Unknown names are allowed (late binding for functions); the caller
/// rejects reserved names as [InvalidDefinition] and requires an empty
/// set for variables.
Set<String> freeDefinitionRefs(MathRow body) {
  final refs = collectVariableRefs(body);
  refs.remove('x');
  return refs;
}

/// Parses a function body into its expression (`null` if unusable).
///
/// Unusable are bodies that do not tokenize or parse, and bodies that
/// are not a plain expression (e.g. a definition).
Expr? parseFunctionBody(MathRow body, {Set<String> userFunctions = const {}}) {
  final parsed = tokenizeRow(body)
      .flatMap((tokens) => Parser.parse(tokens, userFunctions: userFunctions));
  return switch (parsed) {
    Ok(value: ExprStatement(:final expr)) => expr,
    _ => null,
  };
}

/// Builds the evaluation environment from [workspace].
///
/// Variables become snapshots; function bodies are parsed and stored
/// raw (with [VarRef]s). The evaluator resolves names on every
/// evaluation (late binding, concept 6.8).
///
/// Bodies are validated at commit and on load. A function whose body
/// still cannot be parsed (damaged data, a builtin that no longer
/// exists) is left out instead of failing: calls to it then report an
/// unknown function, and everything else keeps working.
Environment environmentOf(Workspace workspace) {
  final userFunctions = workspace.functions.keys.toSet();
  final functions = <String, ResolvedFunction>{};
  for (final entry in workspace.functions.entries) {
    final def = entry.value;
    final body = parseFunctionBody(def.body, userFunctions: userFunctions);
    if (body == null) continue;
    functions[entry.key] = ResolvedFunction(
      name: def.name,
      param: def.param,
      body: body,
    );
  }
  return Environment(
    variables: {
      for (final entry in workspace.variables.entries)
        entry.key: entry.value.value,
    },
    functions: functions,
  );
}
