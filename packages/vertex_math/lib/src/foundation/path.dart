import 'package:meta/meta.dart';

/// One step into a slot: node [nodeIndex] in the parent row, slot
/// [slotIndex] there.
@immutable
final class PathStep {
  /// Creates a path step.
  const PathStep(this.nodeIndex, this.slotIndex);

  /// Index of the structure node in the parent row.
  final int nodeIndex;

  /// Index of the slot within the node.
  final int slotIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PathStep &&
          other.nodeIndex == nodeIndex &&
          other.slotIndex == slotIndex);

  @override
  int get hashCode => Object.hash(nodeIndex, slotIndex);

  @override
  String toString() => '($nodeIndex,$slotIndex)';
}

/// Path to a row in the editor tree.
///
/// Empty = root row. Errors from parser and evaluator carry this path
/// so the cursor can jump to the error position.
@immutable
final class EditorPath {
  /// Creates a path (empty list = root row).
  EditorPath([List<PathStep>? steps])
    : steps = steps == null ? const [] : List.unmodifiable(steps);

  /// The path steps from the root to the row.
  final List<PathStep> steps;

  /// `true` for the root row.
  bool get isRoot => steps.isEmpty;

  /// Appends [step] and returns the new path.
  EditorPath child(PathStep step) => EditorPath([...steps, step]);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! EditorPath || other.steps.length != steps.length) {
      return false;
    }
    for (var i = 0; i < steps.length; i++) {
      if (other.steps[i] != steps[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(steps);

  @override
  String toString() => steps.isEmpty ? '<root>' : steps.join('/');
}
