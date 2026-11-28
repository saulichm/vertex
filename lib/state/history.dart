import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../model/history.dart';
import 'persistence.dart';
import 'settings.dart';

export '../model/history.dart';

/// Manages the history (concept 5.1, 11.3).
///
/// At most 1000 entries; the oldest are discarded (concept 10.10).
/// Starts with the loaded values ([initialHistoryProvider]).
final class HistoryNotifier extends Notifier<HistoryState> {
  /// Maximum number of entries.
  static const int maxEntries = HistoryState.maxEntries;

  int _counter = 0;

  @override
  HistoryState build() => ref.watch(initialHistoryProvider);

  /// Appends an entry and returns it.
  HistoryEntry addEntry({
    required HistoryKind kind,
    required MathRow input,
    Value? result,
    String? definedName,
    required AngleMode angleMode,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now();
    final entry = HistoryEntry(
      id: '${time.microsecondsSinceEpoch}-${_counter++}',
      kind: kind,
      input: input,
      result: result,
      definedName: definedName,
      angleMode: angleMode,
      createdAt: time,
    );
    var entries = [...state.entries, entry];
    if (entries.length > maxEntries) {
      entries = entries.sublist(entries.length - maxEntries);
    }
    state = HistoryState(entries: entries, ans: state.ans);
    return entry;
  }

  /// Sets `ans` (calculations only, concept 6.5).
  void setAns(Value value) {
    state = HistoryState(entries: state.entries, ans: value);
  }

  /// Toggles the representation of [id] (tap on the result).
  ///
  /// Switches between the standard form and the visibly different one:
  /// fraction ↔ decimal for rational non-integer values, integers ↔
  /// decimal for a non-decimal display base. Without an alternative (e.g.
  /// approximate values) nothing happens: a tap without a visible effect
  /// looked like a defect.
  void cycleDisplay(String id) {
    final entries = state.entries.toList();
    final index = entries.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final entry = entries[index];
    final result = entry.result;
    if (entry.display == DisplayOverride.engineering) {
      entries[index] = entry.copyWith(clearDisplay: true);
      state = HistoryState(entries: entries, ans: state.ans);
      return;
    }
    if (result is! RationalValue) return;
    final settings = ref.read(settingsProvider);
    final auto = settings.formatMode == NumberFormatMode.auto;
    if (!result.isInteger) {
      final standardIsFraction =
          auto &&
          settings.preferFractions &&
          result.den <= BigInt.from(1000000);
      final currentlyFraction = switch (entry.display) {
        DisplayOverride.fraction || DisplayOverride.mixedFraction => true,
        DisplayOverride.decimal || DisplayOverride.engineering => false,
        null => standardIsFraction,
      };
      final nextFraction = !currentlyFraction;
      entries[index] = nextFraction == standardIsFraction
          ? entry.copyWith(clearDisplay: true)
          : entry.copyWith(
              display: nextFraction
                  ? DisplayOverride.fraction
                  : DisplayOverride.decimal,
            );
    } else if (entry.display != null) {
      entries[index] = entry.copyWith(clearDisplay: true);
    } else if (auto && settings.displayBase != 10) {
      entries[index] = entry.copyWith(display: DisplayOverride.decimal);
    } else {
      return;
    }
    state = HistoryState(entries: entries, ans: state.ans);
  }

  /// Engineering notation for this entry only; the computed value stays exact.
  void toggleEngineeringDisplay(String id) {
    final index = state.entries.indexWhere((entry) => entry.id == id);
    if (index < 0 || state.entries[index].result == null) return;
    final entries = state.entries.toList();
    final entry = entries[index];
    entries[index] = entry.display == DisplayOverride.engineering
        ? entry.copyWith(clearDisplay: true)
        : entry.copyWith(display: DisplayOverride.engineering);
    state = HistoryState(entries: entries, ans: state.ans);
  }

  /// Deletes all entries and returns them for undo (concept 5.5).
  ///
  /// `ans` is kept (invisible, still usable).
  List<HistoryEntry> clear() {
    final removed = state.entries;
    state = HistoryState(ans: state.ans);
    return removed;
  }

  /// Restores [entries] (undo of [clear]).
  ///
  /// Entries created after the deletion are kept (appended, IDs are
  /// unique). As with [addEntry], at most [maxEntries] (the newest) are
  /// kept.
  void restoreEntries(List<HistoryEntry> entries) {
    final snapshotIds = {for (final entry in entries) entry.id};
    var merged = [
      ...entries,
      for (final entry in state.entries)
        if (!snapshotIds.contains(entry.id)) entry,
    ];
    if (merged.length > maxEntries) {
      merged = merged.sublist(merged.length - maxEntries);
    }
    state = HistoryState(entries: merged, ans: state.ans);
  }

  /// Resets history and `ans`.
  void reset() => state = HistoryState();
}

/// Current history with `ans`.
final historyProvider = NotifierProvider<HistoryNotifier, HistoryState>(
  HistoryNotifier.new,
);
