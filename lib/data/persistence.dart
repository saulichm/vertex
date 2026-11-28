import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:vertex_math/vertex_math.dart';

import '../model/history.dart';
import '../model/settings.dart';
import 'json_store.dart';
import 'repositories.dart';

/// What went wrong with stored data when it was loaded.
enum StorageProblem {
  /// Some data could not be loaded and is left untouched: changes to it
  /// are not kept in this session ([JsonStore.hasStorageProblem]).
  notKept,

  /// Some entries could not be read and were left out; a copy of the
  /// document was kept ([JsonStore.incompleteDocuments]).
  incomplete,
}

/// Problem found while loading [store] (`null` if none; the graver one
/// if both occurred).
StorageProblem? storageProblemOf(JsonStore store) {
  if (store.hasStorageProblem) return StorageProblem.notKept;
  if (store.incompleteDocuments.isNotEmpty) return StorageProblem.incomplete;
  return null;
}

/// Opens the document store in the directory that [locate] returns.
///
/// If the directory cannot be determined, the app still starts: with a
/// store in memory, marked [JsonStore.volatile].
Future<JsonStore> openStore(Future<Directory> Function() locate) async {
  try {
    return JsonStore(FileStoreBackend(await locate()));
  } on Object catch (error) {
    debugPrint('Persistence: no app directory: ${error.runtimeType}');
    return JsonStore(MemoryStoreBackend(), volatile: true);
  }
}

/// Loaded persistence state (one load for all documents).
typedef PersistedState = ({
  Settings settings,
  Workspace workspace,
  HistoryState history,
});

/// Loads settings, workspace and history from [store].
///
/// Applies the angle mode on launch (concept 5.5): `deg`/`rad` override
/// the stored mode, `last` keeps it.
Future<PersistedState> loadPersistedState(JsonStore store) async {
  final settingsRepo = JsonRepositories.settings(store);
  final workspaceRepo = JsonRepositories.workspace(store);
  final historyRepo = JsonRepositories.history(store);
  final loaded = await (
    settingsRepo.load(),
    workspaceRepo.load(),
    historyRepo.load(),
  ).wait;
  var settings = loaded.$1;
  settings = switch (settings.angleStart) {
    AngleStartPref.deg => settings.copyWith(angleMode: AngleMode.deg),
    AngleStartPref.rad => settings.copyWith(angleMode: AngleMode.rad),
    AngleStartPref.last => settings,
  };
  return (settings: settings, workspace: loaded.$2, history: loaded.$3);
}
