import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../data/json_store.dart';
import '../data/persistence.dart';
import '../data/repositories.dart';
import 'history.dart';
import 'settings.dart';
import 'workspace.dart';

export '../data/persistence.dart' show StorageProblem;

/// Document store (tests use the memory backend).
///
/// `main()` overrides it with the file backend in the app directory.
final storeProvider = Provider<JsonStore>(
  (ref) => JsonStore(MemoryStoreBackend()),
);

/// Problem found while loading the stored data (`null` if none); the
/// app shell says so once. Read after loading: `main()` loads before the
/// first frame.
final storageProblemProvider = Provider<StorageProblem?>(
  (ref) => storageProblemOf(ref.watch(storeProvider)),
);

/// `true` while changes cannot be written ([JsonStore.writeFailing]);
/// the app shell says so when that begins.
final storageWriteFailingProvider =
    NotifierProvider<StorageWriteFailingNotifier, bool>(
      StorageWriteFailingNotifier.new,
    );

/// Follows [JsonStore.writeFailing] of the current store.
final class StorageWriteFailingNotifier extends Notifier<bool> {
  @override
  bool build() {
    final failing = ref.watch(storeProvider).writeFailing;
    void update() => state = failing.value;
    failing.addListener(update);
    ref.onDispose(() => failing.removeListener(update));
    return failing.value;
  }
}

/// Loaded settings (initial state for [settingsProvider]).
///
/// `main()` overrides it with the persisted values (including the angle
/// mode on launch, concept 5.5).
final initialSettingsProvider = Provider<Settings>((ref) => const Settings());

/// Loaded workspace (initial state for `workspaceProvider`).
final initialWorkspaceProvider = Provider<Workspace>((ref) => Workspace.empty);

/// Loaded history (initial state for `historyProvider`).
final initialHistoryProvider = Provider<HistoryState>((ref) => HistoryState());

/// Wires [container] to [store]: every change to settings, workspace
/// or history is saved (debounced).
void attachPersistence(ProviderContainer container, JsonStore store) {
  final settingsRepo = JsonRepositories.settings(store);
  final workspaceRepo = JsonRepositories.workspace(store);
  final historyRepo = JsonRepositories.history(store);
  container.listen<Settings>(settingsProvider, (_, next) {
    settingsRepo.save(next);
  });
  container.listen<Workspace>(workspaceProvider, (_, next) {
    workspaceRepo.save(next);
  });
  container.listen<HistoryState>(historyProvider, (_, next) {
    historyRepo.save(next);
  });
}
