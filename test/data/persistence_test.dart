import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/data/codecs.dart';
import 'package:vertex/data/json_store.dart';
import 'package:vertex/data/persistence.dart';
import 'package:vertex/data/repositories.dart';
import 'package:vertex/state/deck_page.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/persistence.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Memory backend that cannot make backup copies.
final class _NoBackupBackend implements StoreBackend {
  final Map<String, String> documents = {};

  @override
  Future<String?> read(String name) async => documents[name];

  @override
  Future<void> write(String name, String content) async {
    documents[name] = content;
  }

  @override
  Future<void> quarantine(String name, String stamp) async {
    documents.remove(name);
  }

  @override
  Future<void> backup(String name, String stamp) async =>
      throw const FileSystemException('no space');
}

void main() {
  group('repositories', () {
    // No stored settings is the first launch: the appearance is asked.
    const firstLaunch = Settings(appearanceChosen: false);

    test('empty store loads defaults', () async {
      final store = JsonStore(MemoryStoreBackend());
      expect(await JsonRepositories.settings(store).load(), firstLaunch);
      expect(await JsonRepositories.workspace(store).load(), Workspace.empty);
      expect(await JsonRepositories.history(store).load(), HistoryState());
    });

    test('damaged store loads defaults', () async {
      final backend = MemoryStoreBackend();
      backend.documents['settings'] = '{{kaputt';
      backend.documents['workspace'] = '{"schemaVersion":1,"data":[]}';
      final store = JsonStore(backend);
      expect(await JsonRepositories.settings(store).load(), firstLaunch);
      expect(await JsonRepositories.workspace(store).load(), Workspace.empty);
    });
  });

  group('entries that cannot be read', () {
    final created = DateTime.utc(2026, 1, 2);
    FunctionDef function(String name, MathRow body) => FunctionDef(
      name: name,
      body: body,
      colorIndex: 0,
      createdAt: created,
      updatedAt: created,
    );

    /// Workspace document with a sound `f` and a `g` whose body does
    /// not parse.
    String workspaceDocument() => jsonEncode({
      'schemaVersion': 1,
      'data': Codecs.workspaceToJson(
        Workspace(
          functions: {
            'f': function('f', MathRow(const [CharNode('x')])),
            'g': function('g', MathRow(const [CharNode('x'), CharNode('+')])),
          },
        ),
      ),
    });

    String? backupOf(Map<String, String> documents, String name) => documents
        .entries
        .where((e) => e.key.startsWith('$name.corrupt-'))
        .map((e) => e.value)
        .singleOrNull;

    test('the rest is loaded, a copy of the document is kept and the '
        'user is told', () async {
      final backend = MemoryStoreBackend();
      final original = workspaceDocument();
      backend.documents['workspace'] = original;
      final store = JsonStore(backend);
      final loaded = await loadPersistedState(store);
      expect(loaded.workspace.functions.keys, ['f']);
      expect(backupOf(backend.documents, 'workspace'), original);
      expect(store.incompleteDocuments, {'workspace'});
      expect(store.hasStorageProblem, isFalse);
      expect(storageProblemOf(store), StorageProblem.incomplete);
    });

    test('the copy survives the saves that follow', () async {
      final backend = MemoryStoreBackend();
      final original = workspaceDocument();
      backend.documents['workspace'] = original;
      final store = JsonStore(backend);
      final loaded = await loadPersistedState(store);
      final container = ProviderContainer(
        overrides: [
          initialWorkspaceProvider.overrideWithValue(loaded.workspace),
        ],
      );
      addTearDown(container.dispose);
      attachPersistence(container, store);
      container.read(workspaceProvider.notifier).toggleVisible('f');
      await store.flush();
      expect(backend.documents['workspace'], isNot(contains('"g"')));
      expect(backupOf(backend.documents, 'workspace'), original);
    });

    test('the document is written without them at once, so the next '
        'launch finds nothing to report', () async {
      final backend = MemoryStoreBackend();
      backend.documents['workspace'] = workspaceDocument();
      final first = JsonStore(backend);
      await loadPersistedState(first);
      await first.flush();
      expect(backend.documents['workspace'], isNot(contains('"g"')));
      expect(backend.documents['workspace'], contains('"f"'));

      final second = JsonStore(backend, clock: () => DateTime.utc(2030));
      final again = await loadPersistedState(second);
      expect(again.workspace.functions.keys, ['f']);
      expect(second.incompleteDocuments, isEmpty);
      expect(storageProblemOf(second), isNull);
      expect(
        backend.documents.keys.where((k) => k.startsWith('workspace.corrupt-')),
        hasLength(1),
      );
    });

    test('history entries and ans', () async {
      final backend = MemoryStoreBackend();
      final original = jsonEncode({
        'schemaVersion': 1,
        'data': {
          'ans': {'kaputt': true},
          'entries': [
            {'id': 7, 'kind': 'calculation'},
          ],
        },
      });
      backend.documents['history'] = original;
      final store = JsonStore(backend);
      final loaded = await loadPersistedState(store);
      expect(loaded.history.entries, isEmpty);
      expect(backupOf(backend.documents, 'history'), original);
      expect(store.incompleteDocuments, {'history'});
    });

    test('a sound document is not copied', () async {
      final backend = MemoryStoreBackend();
      final store = JsonStore(backend);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      attachPersistence(container, store);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await store.flush();
      final reloaded = JsonStore(backend);
      await loadPersistedState(reloaded);
      expect(backend.documents.keys, ['workspace']);
      expect(storageProblemOf(reloaded), isNull);
    });

    test('file backend: the copy is the document as it was on disk', () async {
      final dir = await Directory.systemTemp.createTemp('vx-incomplete');
      addTearDown(() => dir.delete(recursive: true));
      final original = workspaceDocument();
      File('${dir.path}/workspace.json').writeAsStringSync(original);
      final store = JsonStore(
        FileStoreBackend(dir),
        clock: () => DateTime.utc(2026, 1, 1, 12),
      );
      final loaded = await loadPersistedState(store);
      expect(loaded.workspace.functions.keys, ['f']);
      expect(
        File('${dir.path}/workspace.corrupt-20260101T120000Z')
            .readAsStringSync(),
        original,
      );
      // Still in place until the cleaned document replaces it.
      expect(File('${dir.path}/workspace.json').readAsStringSync(), original);
      await store.flush();
      expect(
        File('${dir.path}/workspace.json').readAsStringSync(),
        isNot(contains('"g"')),
      );
    });

    test('without a copy the document is left untouched', () async {
      final backend = _NoBackupBackend();
      final original = workspaceDocument();
      backend.documents['workspace'] = original;
      final store = JsonStore(backend);
      final loaded = await loadPersistedState(store);
      expect(loaded.workspace.functions.keys, ['f']);
      expect(store.readOnlyDocuments, {'workspace'});
      expect(storageProblemOf(store), StorageProblem.notKept);

      final container = ProviderContainer(
        overrides: [
          initialWorkspaceProvider.overrideWithValue(loaded.workspace),
        ],
      );
      addTearDown(container.dispose);
      attachPersistence(container, store);
      container.read(workspaceProvider.notifier).toggleVisible('f');
      await store.flush();
      expect(backend.documents, {'workspace': original});
    });
  });

  group('persistence wiring', () {
    test('changes are saved', () async {
      final store = JsonStore(MemoryStoreBackend());
      final container = ProviderContainer();
      addTearDown(container.dispose);
      attachPersistence(container, store);
      container.read(settingsProvider.notifier).setTheme(ThemePreference.dark);
      container
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('5')]),
            RationalValue.fromInt(5),
          );
      await store.flush();
      final reloaded = await loadPersistedState(store);
      expect(reloaded.settings.theme, ThemePreference.dark);
      expect(reloaded.workspace.variables.keys, ['a']);
      expect(
        reloaded.workspace.variables['a']!.value,
        RationalValue.fromInt(5),
      );
    });

    test('angle mode on launch (deg/rad/last)', () async {
      Future<AngleMode> modeAfterRestart(AngleStartPref pref) async {
        final store = JsonStore(MemoryStoreBackend());
        final container = ProviderContainer();
        addTearDown(container.dispose);
        attachPersistence(container, store);
        final settings = container.read(settingsProvider.notifier)
          ..setAngleMode(AngleMode.rad)
          ..setAngleStart(pref);
        expect(settings, isNotNull);
        await store.flush();
        return (await loadPersistedState(store)).settings.angleMode;
      }

      expect(await modeAfterRestart(AngleStartPref.last), AngleMode.rad);
      expect(await modeAfterRestart(AngleStartPref.deg), AngleMode.deg);
      expect(await modeAfterRestart(AngleStartPref.rad), AngleMode.rad);
    });

    test('a restart keeps all data (file backend)', () async {
      final dir = await Directory.systemTemp.createTemp('vx-restart');
      addTearDown(() => dir.delete(recursive: true));
      // First session: create data.
      final store1 = JsonStore(FileStoreBackend(dir));
      final first = ProviderContainer();
      addTearDown(first.dispose);
      attachPersistence(first, store1);
      first.read(settingsProvider.notifier).setFormatDigits(3);
      first
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('5')]),
            RationalValue.fromInt(5),
            now: DateTime.utc(2026, 1, 1),
          );
      first
          .read(workspaceProvider.notifier)
          .defineFunction(
            'f',
            MathRow(const [CharNode('x')]),
            now: DateTime.utc(2026, 1, 2),
          );
      first
          .read(historyProvider.notifier)
          .addEntry(
            kind: HistoryKind.calculation,
            input: MathRow(const [CharNode('1')]),
            result: RationalValue.fromInt(1),
            angleMode: AngleMode.deg,
            now: DateTime.utc(2026, 1, 3),
          );
      await store1.flush();
      // Second session: fresh container, same directory.
      final store2 = JsonStore(FileStoreBackend(dir));
      final persisted = await loadPersistedState(store2);
      final second = ProviderContainer(
        overrides: [
          initialSettingsProvider.overrideWithValue(persisted.settings),
          initialWorkspaceProvider.overrideWithValue(persisted.workspace),
          initialHistoryProvider.overrideWithValue(persisted.history),
        ],
      );
      addTearDown(second.dispose);
      expect(second.read(settingsProvider).formatDigits, 3);
      final workspace = second.read(workspaceProvider);
      expect(workspace.variables.keys, ['a']);
      expect(workspace.functions.keys, ['f']);
      expect(workspace.functions['f']!.visible, isTrue);
      final history = second.read(historyProvider);
      expect(history.entries, hasLength(1));
      expect(history.entries.single.result, RationalValue.fromInt(1));
    });

    test('a restart starts on the first deck page, in decimal', () async {
      final backend = MemoryStoreBackend();
      final store = JsonStore(backend);
      final first = ProviderContainer();
      addTearDown(first.dispose);
      attachPersistence(first, store);
      first.read(deckPageProvider.notifier).show(2);
      first.read(settingsProvider.notifier)
        ..setDisplayBase(16)
        ..setFormatDigits(3);
      await store.flush();
      final persisted = await loadPersistedState(store);
      final second = ProviderContainer(
        overrides: [
          initialSettingsProvider.overrideWithValue(persisted.settings),
        ],
      );
      addTearDown(second.dispose);
      expect(second.read(settingsProvider).formatDigits, 3);
      expect(second.read(deckPageProvider), 0);
      expect(second.read(settingsProvider).displayBase, 10);
    });

    test('the appearance is asked on the first launch only', () async {
      final store = JsonStore(MemoryStoreBackend());
      final persisted = await loadPersistedState(store);
      expect(persisted.settings.appearanceChosen, isFalse);
      final first = ProviderContainer(
        overrides: [
          initialSettingsProvider.overrideWithValue(persisted.settings),
        ],
      );
      addTearDown(first.dispose);
      attachPersistence(first, store);
      first.read(settingsProvider.notifier)
        ..setTheme(ThemePreference.dark)
        ..confirmAppearance();
      await store.flush();
      final again = (await loadPersistedState(store)).settings;
      expect(again.appearanceChosen, isTrue);
      expect(again.theme, ThemePreference.dark);
    });

    test('settings stored before the choice existed ask for it once', () {
      final settings = Codecs.settingsFromJson({'theme': 'light'});
      expect(settings.theme, ThemePreference.light);
      expect(settings.appearanceChosen, isFalse);
    });

    test('a document that still names a deck page and a number system '
        'is read without them', () {
      final settings = Codecs.settingsFromJson({
        'formatDigits': 3,
        'lastDeckPage': 2,
        'displayBase': 16,
      });
      expect(settings.formatDigits, 3);
      expect(settings.displayBase, 10);
    });
  });
}
