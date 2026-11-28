import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import 'history.dart';

/// Clock for time rules (minus chain rule); tests inject a fake clock.
typedef Clock = DateTime Function();

/// System clock (overridable in tests).
final clockProvider = Provider<Clock>((ref) => DateTime.now);

/// Current commit error (message until the next input, concept 6.5).
final commitErrorProvider = NotifierProvider<CommitErrorNotifier, MathError?>(
  CommitErrorNotifier.new,
);

/// Current commit error.
final class CommitErrorNotifier extends Notifier<MathError?> {
  @override
  MathError? build() => null;

  /// Shows [error] (a commit failed).
  void show(MathError error) => state = error;

  /// Removes the message (next input, successful commit).
  void clear() => state = null;
}

/// Shake counter (every failed commit increments it; the widget animates).
final commitShakeProvider = NotifierProvider<CommitShakeNotifier, int>(
  CommitShakeNotifier.new,
);

/// Shake counter.
final class CommitShakeNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Increments the counter (triggers the shake animation).
  void bump() => state++;
}

/// Flight animation of the last commit (consumed by the calculator screen).
final class CommitFx {
  const CommitFx({
    required this.inputRow,
    required this.entryId,
    required this.kind,
    this.value,
  });

  /// Input as committed (source of the animation).
  final MathRow inputRow;

  /// ID of the new history entry (landing position).
  final String entryId;
  final HistoryKind kind;

  /// Result for calculations (preview → result).
  final Value? value;
}

/// Last commit for the flight animation (`null` = consumed).
final lastCommitProvider = NotifierProvider<LastCommitNotifier, CommitFx?>(
  LastCommitNotifier.new,
);

/// Last commit for the flight animation.
final class LastCommitNotifier extends Notifier<CommitFx?> {
  @override
  CommitFx? build() => null;

  /// Announces a commit (the calculator screen starts the flight).
  void emit(CommitFx commit) => state = commit;

  /// Consumes the commit (flight finished or skipped).
  void clear() => state = null;
}

/// Current calculation in the display (concept 5.1, as on a school
/// calculator).
///
/// After `=`, expression and result stay in the display until AC
/// discards them or a new input begins. Independent of the history: AC
/// only removes the display, the entry stays in the history.
final currentCalcProvider =
    NotifierProvider<CurrentCalcNotifier, HistoryEntry?>(
      CurrentCalcNotifier.new,
    );

/// Holds the last committed entry for the display.
final class CurrentCalcNotifier extends Notifier<HistoryEntry?> {
  @override
  HistoryEntry? build() => null;

  /// Shows [entry] as the current calculation.
  void show(HistoryEntry entry) => state = entry;

  /// Discards the display (AC, new input).
  void clear() => state = null;
}

/// Overwrite info for the snackbar with undo (concept 6.5).
final class OverrideInfo {
  const OverrideInfo({required this.name, this.variable, this.function});

  final String name;

  /// Displaced definition (exactly one is set).
  final VariableDef? variable;
  final FunctionDef? function;
}

/// Last overwrite (`null` = none/consumed).
final overrideEventProvider = NotifierProvider<OverrideNotifier, OverrideInfo?>(
  OverrideNotifier.new,
);

/// Last overwrite.
final class OverrideNotifier extends Notifier<OverrideInfo?> {
  @override
  OverrideInfo? build() => null;

  /// Reports that a commit replaced a definition.
  void emit(OverrideInfo info) => state = info;

  /// Consumes the message (snackbar shown).
  void clear() => state = null;
}

/// Pending tip (`null` = none/consumed).
final tipEventProvider = NotifierProvider<TipNotifier, String?>(
  TipNotifier.new,
);

/// Pending tip.
final class TipNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  /// Requests showing the tip [id] ([TipIds]).
  void emit(String id) => state = id;

  /// Consumes the tip (shown).
  void clear() => state = null;
}

/// Pending result announcement (`null` = none/consumed, 10.13).
///
/// Only the value travels here; sending (platform channel) is done by
/// the calculator page, so the notifier stays testable without a widget
/// binding.
final announceEventProvider = NotifierProvider<AnnounceNotifier, Value?>(
  AnnounceNotifier.new,
);

/// Pending result announcement.
final class AnnounceNotifier extends Notifier<Value?> {
  @override
  Value? build() => null;

  /// Requests announcing [value] (result of a commit).
  void emit(Value value) => state = value;

  /// Consumes the announcement (announced).
  void clear() => state = null;
}

/// Result of a commit (for tests and internal branching).
final class CommitOutcome {
  const CommitOutcome({
    this.empty = false,
    this.error,
    this.entry,
    this.value,
    this.override,
    this.tip,
  });

  /// `true` for an empty input (no effect).
  final bool empty;

  /// Error (no commit; message + shake + haptics are set).
  final MathError? error;

  /// New history entry on success.
  final HistoryEntry? entry;

  /// Result for calculations/variable definitions.
  final Value? value;

  /// Overwritten definition (snackbar with undo).
  final OverrideInfo? override;

  /// Tip ID (one-time, e.g. the exponent tip).
  final String? tip;

  bool get ok => !empty && error == null;
}

/// Save requests of the detail editor (counter, consumed by the detail).
final detailSaveRequestProvider =
    NotifierProvider<DetailSaveRequestNotifier, int>(
      DetailSaveRequestNotifier.new,
    );

/// Save requests of the detail editor.
final class DetailSaveRequestNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Requests saving (the detail view saves).
  void bump() => state++;
}

/// Accept requests of the graph editor (counter, consumed by the sheet).
final graphAcceptRequestProvider =
    NotifierProvider<GraphAcceptRequestNotifier, int>(
      GraphAcceptRequestNotifier.new,
    );

/// Accept requests of the graph editor.
final class GraphAcceptRequestNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Requests accepting (the sheet ends editing).
  void bump() => state++;
}
