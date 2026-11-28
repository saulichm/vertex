import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/data/json_store.dart';

void main() {
  group('JsonStore (memory backend)', () {
    test('save + flush + load (round trip)', () async {
      final store = JsonStore(MemoryStoreBackend());
      expect(await store.load('settings'), isNull);
      store.save('settings', {'a': 1});
      await store.flush();
      expect(await store.load('settings'), {'a': 1});
    });

    test('pending writes win', () async {
      final store = JsonStore(MemoryStoreBackend());
      store.save('settings', {'a': 1});
      await store.flush();
      store.save('settings', {'a': 2});
      // Not flushed yet, readable with the current state anyway.
      expect(await store.load('settings'), {'a': 2});
    });

    test('damaged documents are null', () async {
      final backend = MemoryStoreBackend();
      final store = JsonStore(backend);
      backend.documents['settings'] = 'not json{';
      expect(await store.load('settings'), isNull);
      backend.documents['settings'] = jsonEncode([1, 2]);
      expect(await store.load('settings'), isNull);
      backend.documents['settings'] = jsonEncode({'data': {}});
      expect(await store.load('settings'), isNull);
      backend.documents['settings'] = jsonEncode({'schemaVersion': 1});
      expect(await store.load('settings'), isNull);
      backend.documents['settings'] = jsonEncode({
        'schemaVersion': 99,
        'data': {},
      });
      expect(await store.load('settings'), isNull);
    });

    test('damaged documents are saved as .corrupt', () async {
      final backend = MemoryStoreBackend();
      final store = JsonStore(backend);
      backend.documents['settings'] = 'not json{';
      expect(await store.load('settings'), isNull);
      expect(
        backend.documents.entries
            .singleWhere((e) => e.key.startsWith('settings.corrupt-'))
            .value,
        'not json{',
      );
      expect(backend.documents.containsKey('settings'), isFalse);
    });

    test('encoding only when writing (lazy)', () {
      FakeAsync().run((async) {
        final store = JsonStore(MemoryStoreBackend());
        var calls = 0;
        for (var i = 0; i < 5; i++) {
          store.saveLazy('history', () {
            calls++;
            return {'i': i};
          });
        }
        expect(calls, 0);
        async.elapse(JsonStore.debounce);
        expect(calls, 1);
      });
    });

    test('writes per document are serialized', () async {
      final backend = _SlowBackend();
      final store = JsonStore(backend);
      store.save('settings', {'a': 1});
      await Future<void>.delayed(
        JsonStore.debounce + const Duration(milliseconds: 20),
      );
      // The first write is still running, flush writes the next one.
      store.save('settings', {'a': 2});
      await store.flush();
      expect(backend.maxConcurrent, 1);
      expect(backend.documents['settings'], contains('"a":2'));
    });

    test('a faulty document does not block others', () async {
      final backend = _FailingBackend('history');
      final store = JsonStore(backend);
      store.save('history', {'a': 1});
      store.save('settings', {'b': 2});
      await store.flush();
      expect(backend.documents['settings'], contains('"b":2'));
    });

    test('a failed write shows in writeFailing until the document is '
        'written again', () async {
      final backend = _FailingBackend('history');
      final store = JsonStore(backend);
      final seen = <bool>[];
      store.writeFailing.addListener(() => seen.add(store.writeFailing.value));
      expect(store.writeFailing.value, isFalse);
      store.save('history', {'a': 1});
      store.save('settings', {'b': 2});
      await store.flush();
      // The write of another document that succeeds does not hide it.
      expect(store.writeFailing.value, isTrue);
      // Another failure of the same document is not reported again.
      store.save('history', {'a': 2});
      await store.flush();
      expect(seen, [true]);
      backend.failing = null;
      store.save('history', {'a': 3});
      await store.flush();
      expect(store.writeFailing.value, isFalse);
      expect(seen, [true, false]);
      expect(backend.documents['history'], contains('"a":3'));
    });

    test('the log of a failed write names the system error, not the '
        'content or the path', () async {
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
      addTearDown(() => debugPrint = original);
      final store = JsonStore(_FailingBackend('history'));
      store.save('history', {'entry': 'private input'});
      await store.flush();
      final log = lines.join('\n');
      expect(log, contains('cannot write history'));
      expect(log, contains('FileSystemException'));
      expect(log, contains('No space left on device'));
      expect(log, contains('28'));
      expect(log, isNot(contains('private input')));
      expect(log, isNot(contains('/secret/place')));
      // Debug builds add the stack.
      expect(log, contains('json_store.dart'));
    });

    test('an error while encoding is logged by its type only', () async {
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
      addTearDown(() => debugPrint = original);
      final store = JsonStore(MemoryStoreBackend());
      store.saveText('history', () => throw StateError('private input'));
      await store.flush();
      expect(store.writeFailing.value, isTrue);
      final log = lines.join('\n');
      expect(log, contains('cannot write history: StateError'));
      expect(log, isNot(contains('private input')));
    });

    test('writing is debounced by 400 ms', () {
      FakeAsync().run((async) {
        final backend = MemoryStoreBackend();
        final store = JsonStore(backend);
        store.save('settings', {'a': 1});
        store.save('settings', {'a': 2});
        async.elapse(const Duration(milliseconds: 399));
        expect(backend.documents, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(backend.documents['settings'], contains('"a":2'));
      });
    });
  });

  group('JsonStore (file backend)', () {
    test('atomic writing leaves no tmp', () async {
      final dir = await Directory.systemTemp.createTemp('vx-store');
      addTearDown(() => dir.delete(recursive: true));
      final store = JsonStore(FileStoreBackend(dir));
      store.save('history', {'entries': []});
      await store.flush();
      expect(File('${dir.path}/history.json').existsSync(), isTrue);
      expect(File('${dir.path}/history.tmp').existsSync(), isFalse);
      expect(await store.load('history'), {'entries': <Object?>[]});
    });

    test('invalid UTF-8 is null and is backed up', () async {
      final dir = await Directory.systemTemp.createTemp('vx-store');
      addTearDown(() => dir.delete(recursive: true));
      File('${dir.path}/settings.json').writeAsBytesSync([0xff, 0xfe, 0x7b]);
      final store = JsonStore(FileStoreBackend(dir));
      expect(await store.load('settings'), isNull);
      expect(
        dir.listSync().where(
          (f) => f.uri.pathSegments.last.startsWith('settings.corrupt-'),
        ),
        hasLength(1),
      );
      expect(File('${dir.path}/settings.json').existsSync(), isFalse);
    });

    test('missing file is null', () async {
      final dir = await Directory.systemTemp.createTemp('vx-store');
      addTearDown(() => dir.delete(recursive: true));
      final store = JsonStore(FileStoreBackend(dir));
      expect(await store.load('settings'), isNull);
    });
  });
}

/// Backend with slow writes, counts simultaneous writes.
final class _SlowBackend implements StoreBackend {
  final Map<String, String> documents = {};
  int _active = 0;
  int maxConcurrent = 0;

  @override
  Future<String?> read(String name) async => documents[name];

  @override
  Future<void> write(String name, String content) async {
    _active++;
    if (_active > maxConcurrent) maxConcurrent = _active;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    documents[name] = content;
    _active--;
  }

  @override
  Future<void> quarantine(String name, String stamp) async {}

  @override
  Future<void> backup(String name, String stamp) async {}
}

/// Backend whose writes fail for [failing] (`null`: none).
final class _FailingBackend implements StoreBackend {
  _FailingBackend(this.failing);

  String? failing;
  final Map<String, String> documents = {};

  @override
  Future<String?> read(String name) async => documents[name];

  @override
  Future<void> write(String name, String content) async {
    if (name == failing) {
      throw const FileSystemException(
        'voll',
        '/secret/place/history.json',
        OSError('No space left on device', 28),
      );
    }
    documents[name] = content;
  }

  @override
  Future<void> quarantine(String name, String stamp) async {}

  @override
  Future<void> backup(String name, String stamp) async {}
}
