import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/haptics.dart';
import 'key_action.dart';

/// Range fields "Custom range" (concept 8.2, numeric).
final rangeFieldsProvider =
    NotifierProvider<RangeFieldsNotifier, RangeFieldsState>(
      RangeFieldsNotifier.new,
    );

/// Numeric fields in canonical form (digits, `.`, leading `-`).
@immutable
final class NumericFieldsState {
  const NumericFieldsState({required this.fields, this.active = 0});

  /// Field texts (range: xMin, xMax, yMin, yMax; table: start, step;
  /// point: x, y).
  final List<String> fields;

  /// Active field.
  final int active;

  NumericFieldsState copyWith({List<String>? fields, int? active}) =>
      NumericFieldsState(
        fields: fields ?? this.fields,
        active: active ?? this.active,
      );

  @override
  bool operator ==(Object other) =>
      other is NumericFieldsState &&
      other.active == active &&
      listEquals(other.fields, fields);

  @override
  int get hashCode => Object.hash(Object.hashAll(fields), active);
}

/// Four range fields [xMin, xMax, yMin, yMax].
typedef RangeFieldsState = NumericFieldsState;

/// Two table fields [start, step].
typedef TableFieldsState = NumericFieldsState;

/// Manages numeric fields: digits, separator, sign, ⌫ and AC only.
///
/// The keypad disables everything else in the numeric variant
/// (`mainFieldSpec`); an action that still arrives is rejected.
abstract base class NumericFieldsNotifier extends Notifier<NumericFieldsState> {
  /// Number of fields.
  int get fieldCount;

  /// Longest accepted field text.
  static const int maxLength = 24;

  @override
  NumericFieldsState build() =>
      NumericFieldsState(fields: List.filled(fieldCount, ''));

  /// Sets the fields (canonical) and activates the first.
  void reset(List<String> fields) {
    assert(fields.length == fieldCount);
    state = NumericFieldsState(fields: List.of(fields));
  }

  /// Activates field [index].
  void setActive(int index) {
    if (index >= 0 && index < fieldCount && state.active != index) {
      state = state.copyWith(active: index);
    }
  }

  /// Processes keys of the numeric keypad with the same haptics as the
  /// editors: light for a change, warning for a rejected key.
  void handleAction(KeyAction action) {
    final current = state.fields[state.active];
    final next = switch (action) {
      InsertCharAction(:final char) => _inserted(current, char),
      BackspaceAction() =>
        current.isEmpty ? current : current.substring(0, current.length - 1),
      // AC only clears the active field (no total loss).
      ClearAction() => '',
      _ => current,
    };
    if (next == current) {
      // ⌫/AC on an empty field are silent, like in the editors.
      if (action is! BackspaceAction && action is! ClearAction) {
        VxHaptics.play(VxHaptic.warning);
      }
      return;
    }
    final fields = List.of(state.fields);
    fields[state.active] = next;
    state = state.copyWith(fields: fields);
    VxHaptics.play(VxHaptic.light);
  }

  String _inserted(String current, String char) {
    if (current.length >= maxLength) return current;
    if (char.length == 1 &&
        char.codeUnitAt(0) >= 48 &&
        char.codeUnitAt(0) <= 57) {
      return '$current$char';
    }
    if (char == '.' || char == ',') {
      return current.contains('.') ? current : '$current.';
    }
    if (char == '−' || char == '-') {
      return current.startsWith('-') ? current.substring(1) : '-$current';
    }
    return current;
  }
}

/// Manages the range fields.
final class RangeFieldsNotifier extends NumericFieldsNotifier {
  @override
  int get fieldCount => 4;
}

/// Table fields start/step (concept 5.4, numeric).
final tableFieldsProvider =
    NotifierProvider<TableFieldsNotifier, TableFieldsState>(
      TableFieldsNotifier.new,
    );

/// Manages the table fields.
final class TableFieldsNotifier extends NumericFieldsNotifier {
  @override
  int get fieldCount => 2;
}

/// Coordinates of the point on a curve [x, y] (concept 8.3, numeric).
final pointFieldsProvider =
    NotifierProvider<PointFieldsNotifier, NumericFieldsState>(
      PointFieldsNotifier.new,
    );

/// Manages the coordinates of the point on a curve.
///
/// One coordinate is entered and the other follows from the curve, so:
///
/// - A field starts with the value of the point. The first digit or
///   separator typed into it replaces that value (the sign key and ⌫
///   change it instead).
/// - A change to one field empties the other: what it showed no longer
///   belongs to the point.
final class PointFieldsNotifier extends NumericFieldsNotifier {
  @override
  int get fieldCount => 2;

  /// Fields that still show the value they were given.
  final Set<int> _untouched = {};

  @override
  void reset(List<String> fields) {
    super.reset(fields);
    _untouched
      ..clear()
      ..addAll([0, 1]);
  }

  @override
  void handleAction(KeyAction action) {
    final active = state.active;
    final before = state.fields[active];
    final replaces =
        _untouched.contains(active) &&
        action is InsertCharAction &&
        action.char != '−' &&
        action.char != '-';
    if (replaces && before.isNotEmpty) {
      final fields = List.of(state.fields);
      fields[active] = '';
      state = state.copyWith(fields: fields);
    }
    super.handleAction(action);
    // Typing the same digit over the old value is a change as well.
    if (!replaces && state.fields[active] == before) return;
    _untouched.remove(active);
    final other = 1 - active;
    if (state.fields[other].isNotEmpty) {
      final fields = List.of(state.fields);
      fields[other] = '';
      state = state.copyWith(fields: fields);
    }
  }
}
