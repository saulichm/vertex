import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/data/json_store.dart';
import 'package:vertex/data/persistence.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/persistence.dart';
import 'package:vertex_math/vertex_math.dart';

/// Backend whose read fails like a disk error.
final class _UnreadableBackend implements StoreBackend {
  final Map<String, String> documents = {};

  @override
  Future<String?> read(String name) async =>
      throw const FileSystemException('I/O error');

  @override
  Future<void> write(String name, String content) async {
    documents[name] = content;
  }

  @override
  Future<void> quarantine(String name, String stamp) async {
    documents.remove(name);
  }

  @override
  Future<void> backup(String name, String stamp) async {}
}

/// Backend whose writes fail while [full] is set.
final class _FullBackend implements StoreBackend {
  bool full = true;
  final Map<String, String> documents = {};

  @override
  Future<String?> read(String name) async => documents[name];

  @override
  Future<void> write(String name, String content) async {
    if (full) throw const FileSystemException('no space');
    documents[name] = content;
  }

  @override
  Future<void> quarantine(String name, String stamp) async {}

  @override
  Future<void> backup(String name, String stamp) async {}
}

/// Stored data is only moved aside when it is really damaged, and is
/// never overwritten with defaults otherwise.
void main() {
  String document(int version) => jsonEncode({
    'schemaVersion': version,
    'data': {'entries': <Object?>[], 'ans': null},
  });

  void addEntry(ProviderContainer container) => container
      .read(historyProvider.notifier)
      .addEntry(
        kind: HistoryKind.calculation,
        input: MathRow(const [CharNode('1')]),
        result: RationalValue.fromInt(1),
        angleMode: AngleMode.deg,
      );

  test(
    'an unreadable document stays in place and is not overwritten',
    () async {
      final backend = _UnreadableBackend();
      backend.documents['history'] = document(1);
      final store = JsonStore(backend);
      final loaded = await loadPersistedState(store);
      expect(loaded.history.entries, isEmpty);
      expect(store.readOnlyDocuments, containsAll(['history', 'settings']));
      expect(store.hasStorageProblem, isTrue);

      final container = ProviderContainer(
        overrides: [storeProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      attachPersistence(container, store);
      addEntry(container);
      await store.flush();
      expect(backend.documents, {'history': document(1)});
    },
  );

  test('a document of a newer version stays in place', () async {
    final backend = MemoryStoreBackend();
    backend.documents['history'] = document(2);
    final store = JsonStore(backend);
    final loaded = await loadPersistedState(store);
    expect(loaded.history.entries, isEmpty);
    expect(store.readOnlyDocuments, {'history'});

    final container = ProviderContainer(
      overrides: [storeProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    attachPersistence(container, store);
    addEntry(container);
    await store.flush();
    expect(backend.documents, {'history': document(2)});
  });

  test('every damage gets its own backup, the newest three are kept', () async {
    final dir = await Directory.systemTemp.createTemp('vx-store');
    addTearDown(() => dir.delete(recursive: true));
    var now = DateTime.utc(2026, 1, 1, 12);
    final file = File('${dir.path}/history.json');
    for (var i = 1; i <= 4; i++) {
      file.writeAsStringSync('{broken $i');
      final store = JsonStore(FileStoreBackend(dir), clock: () => now);
      expect(await store.load('history'), isNull);
      expect(store.hasStorageProblem, isFalse);
      now = now.add(const Duration(minutes: 1));
    }
    final backups = dir.listSync().map((f) => f.uri.pathSegments.last).toList()
      ..sort();
    expect(backups, [
      'history.corrupt-20260101T120100Z',
      'history.corrupt-20260101T120200Z',
      'history.corrupt-20260101T120300Z',
    ]);
    expect(File('${dir.path}/${backups.last}').readAsStringSync(), '{broken 4');
  });

  test('without an app directory the store works in memory', () async {
    final store = await openStore(
      () async => throw const FileSystemException('no directory'),
    );
    expect(store.volatile, isTrue);
    expect(store.hasStorageProblem, isTrue);
    store.save('settings', {'a': 1});
    expect(await store.load('settings'), {'a': 1});
  });

  testWidgets('the app says once that changes are not kept', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProblemProvider.overrideWithValue(StorageProblem.notKept),
        ],
        child: const VertexApp(locale: Locale('en')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the app says once that entries were left out', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProblemProvider.overrideWithValue(StorageProblem.incomplete),
        ],
        child: const VertexApp(locale: Locale('en')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('were left out'), findsOneWidget);
    expect(find.textContaining('could not be loaded'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the problem of the store reaches the app without an '
      'override', (tester) async {
    final store = JsonStore(MemoryStoreBackend(), volatile: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: const VertexApp(locale: Locale('en')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a write that fails while the app runs is announced when it '
      'starts to fail', (tester) async {
    final backend = _FullBackend();
    final store = JsonStore(backend);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(store)],
        child: const VertexApp(locale: Locale('en')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    attachPersistence(container, store);
    expect(find.textContaining('could not be saved'), findsNothing);

    addEntry(container);
    await tester.runAsync(store.flush);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('could not be saved'), findsOneWidget);
    // The message goes away; a further failed attempt does not repeat it.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('could not be saved'), findsNothing);
    addEntry(container);
    await tester.runAsync(store.flush);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('could not be saved'), findsNothing);

    // Writing works again, then fails again: announced anew.
    backend.full = false;
    addEntry(container);
    await tester.runAsync(store.flush);
    await tester.pump();
    expect(backend.documents.keys, contains('history'));
    backend.full = true;
    addEntry(container);
    await tester.runAsync(store.flush);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('could not be saved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
