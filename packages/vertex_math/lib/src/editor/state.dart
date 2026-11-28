import 'package:meta/meta.dart';

import '../foundation/path.dart';
import 'cursor.dart';
import 'nodes.dart';

/// Feedback of an editor operation for haptics (concept 11.1).
enum EditFeedback {
  /// The operation was performed (the state has changed).
  ok,

  /// The operation was impossible (state unchanged).
  rejected,
}

/// Immutable editor state (concept 11.1).
@immutable
final class EditorState {
  /// Creates a state.
  const EditorState({
    required this.root,
    required this.cursor,
    this.markedStructure,
  });

  /// Creates the empty initial state.
  factory EditorState.empty() =>
      EditorState(root: const MathRow(), cursor: Cursor(EditorPath(), 0));

  /// The root row.
  final MathRow root;

  /// The cursor position.
  final Cursor cursor;

  /// Path of the marked structure for two-step deletion (7.5), or `null`.
  ///
  /// The path points to the row *inside* the marked structure from which
  /// it was marked (first slot); the marked node is the parent node of
  /// the last path step.
  final EditorPath? markedStructure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EditorState &&
          other.root == root &&
          other.cursor == cursor &&
          other.markedStructure == markedStructure);

  @override
  int get hashCode => Object.hash(root, cursor, markedStructure);

  @override
  String toString() => 'EditorState($root, $cursor, $markedStructure)';
}
