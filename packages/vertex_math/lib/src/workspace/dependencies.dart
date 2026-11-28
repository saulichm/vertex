import '../editor/nodes.dart';
import '../foundation/errors.dart';
import 'definitions.dart';

/// Dependencies between definitions (concept 6.8, 10.2).
///
/// Variables store snapshots (no edges); functions depend on the user
/// functions they call. Cycles are detected at commit and rejected.
abstract final class Dependencies {
  /// Called user functions per defined function.
  static Map<String, Set<String>> functionEdges(Workspace workspace) => {
    for (final entry in workspace.functions.entries)
      entry.key: collectFunctionRefs(entry.value.body)
          .intersection(workspace.functions.keys.toSet()),
  };

  /// Searches for a cycle assuming that [name] gets the body [body].
  ///
  /// Returns the chain (`['f', 'g', 'f']`) or `null` without a cycle.
  static List<String>? findCycle(
    Workspace workspace,
    String name,
    MathRow body,
  ) {
    // Existing edges to the new name count as well (e.g. g → new f).
    final universe = {...workspace.functions.keys, name};
    final edges = <String, Set<String>>{
      for (final entry in workspace.functions.entries)
        entry.key: collectFunctionRefs(entry.value.body).intersection(universe),
    };
    edges[name] = collectFunctionRefs(body).intersection(universe);
    // Depth-first search from [name]; only there can the new cycle arise.
    final path = <String>[name];
    final onPath = <String>{name};
    bool visit(String current) {
      for (final next in edges[current] ?? const <String>{}) {
        if (next == name) {
          path.add(name);
          return true;
        }
        if (onPath.contains(next)) continue;
        onPath.add(next);
        path.add(next);
        if (visit(next)) return true;
        path.removeLast();
        onPath.remove(next);
      }
      return false;
    }

    return visit(name) ? path : null;
  }

  /// Names of the functions in [workspace] that lie on a cycle.
  ///
  /// Empty for every workspace built through commits; damaged or
  /// hand-edited data can contain cycles, and such functions can never
  /// be evaluated.
  static Set<String> functionsOnCycles(Workspace workspace) => {
    for (final entry in workspace.functions.entries)
      if (findCycle(workspace, entry.key, entry.value.body) != null) entry.key,
  };

  /// Checks the definition of [name] with [body] for cycles.
  ///
  /// Returns `null` without a cycle, otherwise [CircularDefinition].
  static MathError? checkAcyclic(
    Workspace workspace,
    String name,
    MathRow body,
  ) {
    final cycle = findCycle(workspace, name, body);
    if (cycle == null) return null;
    return CircularDefinition(chain: cycle);
  }
}
