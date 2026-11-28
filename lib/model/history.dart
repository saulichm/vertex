import 'package:flutter/foundation.dart';
import 'package:vertex_math/vertex_math.dart';

/// Kind of history entry (concept 11.3).
enum HistoryKind {
  /// Calculation with a result snapshot.
  calculation,

  /// Expression with a free `x` (function card).
  function,

  /// Variable definition (`a ≔ …`).
  variableDefinition,

  /// Function definition (`f(x) ≔ …`).
  functionDefinition,
}

/// History entry (concept 11.3).
///
/// Entries are snapshots: the source is always the editor tree, the
/// result the full-precision value. The display formats when reading.
@immutable
final class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.kind,
    required this.input,
    this.result,
    this.definedName,
    required this.angleMode,
    this.display,
    required this.createdAt,
  });

  /// ID that sorts by time (`microsecond counter`).
  final String id;
  final HistoryKind kind;

  /// Input as committed (source for editing, UC10).
  final MathRow input;

  /// Result snapshot (calculations only).
  final Value? result;

  /// Defined name (for definitions) or after "Graph ▸" (M7).
  final String? definedName;

  /// Angle mode at commit (snapshot).
  final AngleMode angleMode;

  /// Representation chosen by tap (decimal | fraction).
  final DisplayOverride? display;

  final DateTime createdAt;

  HistoryEntry copyWith({
    DisplayOverride? display,
    bool clearDisplay = false,
  }) => HistoryEntry(
    id: id,
    kind: kind,
    input: input,
    result: result,
    definedName: definedName,
    angleMode: angleMode,
    display: clearDisplay ? null : (display ?? this.display),
    createdAt: createdAt,
  );

  @override
  bool operator ==(Object other) =>
      other is HistoryEntry &&
      other.id == id &&
      other.kind == kind &&
      other.input == input &&
      other.result == result &&
      other.definedName == definedName &&
      other.angleMode == angleMode &&
      other.display == display &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    input,
    result,
    definedName,
    angleMode,
    display,
    createdAt,
  );
}

/// History state: entries (oldest first) and `ans`.
@immutable
final class HistoryState {
  /// Maximum number of entries (concept 10.10); the oldest are
  /// discarded.
  static const int maxEntries = 1000;

  HistoryState({List<HistoryEntry>? entries, Value? ans})
    : entries = List.unmodifiable(entries ?? const <HistoryEntry>[]),
      ans = ans ?? RationalValue.fromInt(0);

  /// Entries, oldest first (the display reverses the order).
  final List<HistoryEntry> entries;

  /// Last calculation result (starts at 0).
  final Value ans;

  @override
  bool operator ==(Object other) =>
      other is HistoryState &&
      other.ans == ans &&
      listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hash(Object.hashAll(entries), ans);
}
