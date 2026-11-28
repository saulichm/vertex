import 'package:meta/meta.dart';

import '../foundation/path.dart';

/// Cursor position: row [row] and index [index] within it (0…n).
@immutable
final class Cursor {
  /// Creates a cursor position.
  const Cursor(this.row, this.index);

  /// Path of the row the cursor is in.
  final EditorPath row;

  /// Position between the nodes (0 = before the first).
  final int index;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Cursor && other.row == row && other.index == index);

  @override
  int get hashCode => Object.hash(row, index);

  @override
  String toString() => '$row:$index';
}
