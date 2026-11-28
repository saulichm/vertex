import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app/licenses.dart';
import 'app/vertex_app.dart';
import 'data/persistence.dart';
import 'state/persistence.dart';

/// Entry point: edge to edge, load persistence, then the app.
///
/// Settings, workspace and history are loaded before the first frame
/// and injected as initial values; every later change is saved
/// (debounced) (concept 10.10).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final store = await openStore(getApplicationSupportDirectory);
  final persisted = await loadPersistedState(store);
  final container = ProviderContainer(
    overrides: [
      storeProvider.overrideWithValue(store),
      initialSettingsProvider.overrideWithValue(persisted.settings),
      initialWorkspaceProvider.overrideWithValue(persisted.workspace),
      initialHistoryProvider.overrideWithValue(persisted.history),
    ],
  );
  attachPersistence(container, store);
  runApp(
    UncontrolledProviderScope(container: container, child: const VertexApp()),
  );
}
