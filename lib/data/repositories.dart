import 'package:flutter/foundation.dart';
import 'package:vertex_math/vertex_math.dart';

import '../model/history.dart';
import '../model/settings.dart';
import 'codecs.dart';
import 'json_store.dart';

/// Load/save settings (concept 10.10).
abstract interface class SettingsRepository {
  /// Loads the settings (defaults if missing/damaged).
  Future<Settings> load();

  /// Saves [settings] (debounced, see [JsonStore.save]).
  void save(Settings settings);
}

/// Load/save the workspace (concept 10.10).
abstract interface class WorkspaceRepository {
  /// Loads the workspace (empty if missing/damaged).
  Future<Workspace> load();

  /// Saves [workspace] (debounced).
  void save(Workspace workspace);
}

/// Load/save the history (concept 10.10).
abstract interface class HistoryRepository {
  /// Loads the history (empty if missing/damaged).
  Future<HistoryState> load();

  /// Saves [state] (debounced).
  void save(HistoryState state);
}

/// JSON file implementation of the repositories (concept 10.10).
///
/// `drift` can later step in behind the interfaces without touching
/// callers.
abstract final class JsonRepositories {
  /// Creates the settings repository on top of [store].
  static SettingsRepository settings(JsonStore store) =>
      _JsonSettingsRepository(store);

  /// Creates the workspace repository on top of [store].
  static WorkspaceRepository workspace(JsonStore store) =>
      _JsonWorkspaceRepository(store);

  /// Creates the history repository on top of [store].
  static HistoryRepository history(JsonStore store) =>
      _JsonHistoryRepository(store);
}

/// Loads [name] and decodes it with [decode] ([fallback] if damaged).
///
/// A document that cannot be decoded is saved before it is overwritten
/// (see [JsonStore.quarantine]). A document that decodes without some
/// of its entries ([decode] calls `onDropped` for each) is loaded
/// without them; a copy of it is kept ([JsonStore.keepIncomplete]) and
/// the cleaned document is written with [save], so the entries are not
/// erased without a backup and the next launch finds a sound document.
Future<T> _load<T>(
  JsonStore store,
  String name,
  T Function(Object? json, void Function() onDropped) decode,
  T fallback,
  void Function(T value) save,
) async {
  final data = await store.load(name);
  if (data == null) return fallback;
  var dropped = 0;
  final T value;
  try {
    value = decode(data, () => dropped++);
  } on Object catch (error) {
    debugPrint('Repository: cannot decode $name: ${error.runtimeType}');
    await store.quarantine(name);
    return fallback;
  }
  if (dropped > 0) {
    debugPrint('Repository: $name: $dropped unreadable entries left out');
    if (await store.keepIncomplete(name)) save(value);
  }
  return value;
}

final class _JsonSettingsRepository implements SettingsRepository {
  const _JsonSettingsRepository(this._store);

  final JsonStore _store;

  @override
  Future<Settings> load() => _load(
    _store,
    'settings',
    // Settings have no entries: a field that cannot be read falls back
    // to its default.
    (json, _) => Codecs.settingsFromJson(json),
    // No stored settings: the first launch, which asks for the
    // appearance.
    const Settings(appearanceChosen: false),
    save,
  );

  @override
  void save(Settings settings) =>
      _store.saveLazy('settings', () => Codecs.settingsToJson(settings));
}

final class _JsonWorkspaceRepository implements WorkspaceRepository {
  const _JsonWorkspaceRepository(this._store);

  final JsonStore _store;

  @override
  Future<Workspace> load() => _load(
    _store,
    'workspace',
    (json, onDropped) => Codecs.workspaceFromJson(json, onDropped: onDropped),
    Workspace.empty,
    save,
  );

  @override
  void save(Workspace workspace) =>
      _store.saveLazy('workspace', () => Codecs.workspaceToJson(workspace));
}

final class _JsonHistoryRepository implements HistoryRepository {
  const _JsonHistoryRepository(this._store);

  final JsonStore _store;

  @override
  Future<HistoryState> load() => _load(
    _store,
    'history',
    (json, onDropped) => Codecs.historyFromJson(json, onDropped: onDropped),
    HistoryState(),
    save,
  );

  @override
  void save(HistoryState state) =>
      _store.saveText('history', () => Codecs.historyToJsonText(state));
}
