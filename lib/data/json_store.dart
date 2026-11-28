import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'migrations.dart';

/// Storage backend: file or memory (concept 10.10).
abstract interface class StoreBackend {
  /// Reads the document [name] (`null` if missing).
  Future<String?> read(String name);

  /// Writes [content] as document [name] (as atomically as possible).
  Future<void> write(String name, String content);

  /// Moves the damaged document [name] aside as
  /// `<name>.corrupt-<stamp>` (best effort) so it is not silently
  /// overwritten; earlier backups are kept.
  Future<void> quarantine(String name, String stamp);

  /// Copies the document [name] to `<name>.corrupt-<stamp>` and leaves
  /// it in place: for a document that is usable but lost entries when
  /// it was read, before the next write replaces it. Earlier backups
  /// are kept as for [quarantine].
  Future<void> backup(String name, String stamp);
}

/// File backend in the directory [directory].
///
/// Writes atomically: write to `<name>.tmp`, `flush`, then `rename`.
final class FileStoreBackend implements StoreBackend {
  /// Creates the file backend for [directory].
  const FileStoreBackend(this.directory);

  /// Target directory (app support directory, already exists).
  final Directory directory;

  @override
  Future<String?> read(String name) async {
    final file = File('${directory.path}/$name.json');
    if (!await file.exists()) return null;
    // Decoded here: invalid UTF-8 is damage ([FormatException]), every
    // other failure is an I/O error and says nothing about the content.
    return utf8.decode(await file.readAsBytes());
  }

  @override
  Future<void> write(String name, String content) async {
    final tmp = File('${directory.path}/$name.tmp');
    await tmp.writeAsString(content, flush: true);
    await tmp.rename('${directory.path}/$name.json');
  }

  @override
  Future<void> quarantine(String name, String stamp) async {
    final file = File('${directory.path}/$name.json');
    if (!await file.exists()) return;
    await file.rename('${directory.path}/$name.corrupt-$stamp');
    await _prune(name);
  }

  @override
  Future<void> backup(String name, String stamp) async {
    final file = File('${directory.path}/$name.json');
    if (!await file.exists()) return;
    await file.copy('${directory.path}/$name.corrupt-$stamp');
    await _prune(name);
  }

  /// Keeps the newest [maxBackups] backups of [name].
  Future<void> _prune(String name) async {
    final prefix = '$name.corrupt-';
    final backups = [
      await for (final entity in directory.list())
        if (entity is File && entity.uri.pathSegments.last.startsWith(prefix))
          entity,
    ]..sort((a, b) => b.path.compareTo(a.path));
    for (final old in backups.skip(maxBackups)) {
      await old.delete();
    }
  }

  /// Backups kept per document.
  static const int maxBackups = 3;
}

/// Storage backend for tests (writes synchronously to memory).
final class MemoryStoreBackend implements StoreBackend {
  /// Stored documents (name → content).
  final Map<String, String> documents = {};

  @override
  Future<String?> read(String name) async => documents[name];

  @override
  Future<void> write(String name, String content) async {
    documents[name] = content;
  }

  @override
  Future<void> quarantine(String name, String stamp) async {
    final content = documents.remove(name);
    if (content != null) documents['$name.corrupt-$stamp'] = content;
  }

  @override
  Future<void> backup(String name, String stamp) async {
    final content = documents[name];
    if (content != null) documents['$name.corrupt-$stamp'] = content;
  }
}

/// JSON document store (concept 10.10).
///
/// Every document has the envelope `{"schemaVersion": 1, "data": …}`.
/// Writing is debounced by 400 ms per document; [flush] writes pending
/// data immediately (app lifecycle `paused`/`detached`).
///
/// [load] reports missing or damaged documents as `null`; the caller
/// then uses defaults: a restart must always succeed.
///
/// A write that fails is logged and shows in [writeFailing]; it never
/// throws into the caller.
final class JsonStore {
  /// Creates the store on top of [backend].
  ///
  /// [volatile] marks a store whose backend does not survive the
  /// session (the app directory was not available).
  JsonStore(this.backend, {this.volatile = false, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// `true` if nothing written here survives the session.
  final bool volatile;

  final DateTime Function() _clock;

  final Set<String> _readOnly = {};

  /// Documents that are left untouched in this session: they could not
  /// be read (I/O error) or come from a newer app version. Loading
  /// returned defaults; saving them is skipped, otherwise the defaults
  /// would overwrite data that is probably intact.
  Set<String> get readOnlyDocuments => Set.unmodifiable(_readOnly);

  /// `true` if some changes of this session will not be kept.
  bool get hasStorageProblem => volatile || _readOnly.isNotEmpty;

  final Set<String> _incomplete = {};

  /// Documents that were loaded without some of their entries, which
  /// could not be read ([keepIncomplete]). A copy of each is kept.
  Set<String> get incompleteDocuments => Set.unmodifiable(_incomplete);

  final Set<String> _failingWrites = {};
  final ValueNotifier<bool> _writeFailing = ValueNotifier(false);

  /// `true` while the last write of at least one document has failed
  /// (full disk, revoked access): the changes since then are only in
  /// memory. Back to `false` once those documents are written again.
  ValueListenable<bool> get writeFailing => _writeFailing;

  /// Debounce for writes (concept 10.10).
  static const Duration debounce = Duration(milliseconds: 400);

  final StoreBackend backend;

  /// Pending documents (JSON text of `data`); encoding only happens
  /// when writing.
  final Map<String, String Function()> _pending = {};
  final Map<String, Timer> _timers = {};

  /// Running write chain per document (serializes writes, because
  /// they all use the same `<name>.tmp`).
  final Map<String, Future<void>> _chains = {};

  /// Loads the `data` object of [name] (`null` if missing/unusable).
  ///
  /// Applies migrations up to [Migrations.currentVersion]. Invalid
  /// JSON, invalid UTF-8 or a wrong envelope count as damage: the
  /// document is moved aside (see [quarantine]) before it can be
  /// overwritten. A document that cannot be read at all (I/O error) or
  /// that a newer app version wrote is not damaged: it stays in place
  /// and becomes read-only for this session ([readOnlyDocuments]).
  Future<Map<String, Object?>?> load(String name) async {
    // Pending writes are more recent than the file.
    if (_pending[name] case final encode?) {
      return jsonDecode(encode()) as Map<String, Object?>;
    }
    final String? raw;
    try {
      raw = await backend.read(name);
    } on FormatException catch (error) {
      debugPrint('JsonStore: cannot decode $name: ${error.runtimeType}');
      await quarantine(name);
      return null;
    } on Object catch (error) {
      debugPrint('JsonStore: cannot read $name: ${error.runtimeType}');
      _readOnly.add(name);
      return null;
    }
    if (raw == null) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (error) {
      // Only the type: the message quotes the document.
      debugPrint('JsonStore: cannot parse $name: ${error.runtimeType}');
      await quarantine(name);
      return null;
    }
    if (decoded is Map<String, Object?> && Migrations.isNewer(decoded)) {
      debugPrint('JsonStore: $name was written by a newer version');
      _readOnly.add(name);
      return null;
    }
    final data = decoded is Map<String, Object?>
        ? Migrations.migrate(decoded)
        : null;
    if (data == null) await quarantine(name);
    return data;
  }

  /// Moves the damaged document [name] aside (best effort, never an
  /// error). The backup name carries the time, so a second damage does
  /// not replace the first backup.
  Future<void> quarantine(String name) async {
    try {
      await backend.quarantine(name, _stamp(_clock().toUtc()));
    } on Object catch (error) {
      debugPrint('JsonStore: cannot back up $name: ${error.runtimeType}');
    }
  }

  /// Records that [name] was loaded without some entries that could
  /// not be read, and keeps a copy of the document as it is on disk:
  /// the next save writes it without them.
  ///
  /// If the copy cannot be made, the document becomes read-only for
  /// this session instead ([readOnlyDocuments]): it is never replaced
  /// without a backup. Returns `true` if the copy exists.
  Future<bool> keepIncomplete(String name) async {
    try {
      await backend.backup(name, _stamp(_clock().toUtc()));
    } on Object catch (error) {
      debugPrint('JsonStore: cannot back up $name: ${error.runtimeType}');
      _readOnly.add(name);
      return false;
    }
    _incomplete.add(name);
    return true;
  }

  /// `yyyyMMddTHHmmssZ`: sorts by time and is valid in a file name.
  static String _stamp(DateTime utc) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${two(utc.month)}${two(utc.day)}'
        'T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }

  /// Schedules writing [data] as [name] (debounced).
  void save(String name, Map<String, Object?> data) =>
      saveLazy(name, () => data);

  /// Like [save], but only encodes when writing, via [encode].
  ///
  /// Saves encoding discarded states when changes come quickly.
  void saveLazy(String name, Map<String, Object?> Function() encode) =>
      saveText(name, () => jsonEncode(encode()));

  /// Like [saveLazy], but [encode] returns the JSON text of the `data`
  /// object itself (for documents that encode incrementally).
  void saveText(String name, String Function() encode) {
    if (_readOnly.contains(name)) return;
    _pending[name] = encode;
    _timers[name]?.cancel();
    _timers[name] = Timer(debounce, () {
      _timers.remove(name);
      final next = _pending.remove(name);
      if (next != null) unawaited(_enqueue(name, next));
    });
  }

  /// Writes all pending documents immediately and also waits for
  /// writes that are already running.
  Future<void> flush() async {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    final pending = Map.of(_pending);
    _pending.clear();
    for (final entry in pending.entries) {
      unawaited(_enqueue(entry.key, entry.value));
    }
    await Future.wait(_chains.values.toList());
  }

  /// Appends writing [name] to its chain (never an error).
  Future<void> _enqueue(String name, String Function() encode) {
    final previous = _chains[name] ?? Future<void>.value();
    late final Future<void> chain;
    chain = previous
        .then((_) async {
          await _write(name, encode());
          _failingWrites.remove(name);
          _writeFailing.value = _failingWrites.isNotEmpty;
        })
        .catchError((Object error, StackTrace stack) {
          _logWriteFailure(name, error, stack);
          _failingWrites.add(name);
          _writeFailing.value = true;
        })
        .whenComplete(() {
          if (identical(_chains[name], chain)) _chains.remove(name);
        });
    _chains[name] = chain;
    return chain;
  }

  /// Logs a failed write of [name]. An I/O error is logged with its
  /// message and the system error, which describe the file system and
  /// not the document; any other error may quote the document, so only
  /// its type is logged. The stack is added in debug builds.
  static void _logWriteFailure(String name, Object error, StackTrace stack) {
    final detail = error is FileSystemException
        ? [
            error.message,
            if (error.osError case final os?)
              '(${os.message}, ${os.errorCode})',
          ].join(' ')
        : '';
    debugPrint(
      'JsonStore: cannot write $name: ${error.runtimeType}'
      '${detail.isEmpty ? '' : ': $detail'}',
    );
    if (kDebugMode) debugPrintStack(stackTrace: stack, maxFrames: 12);
  }

  /// Writes a document with the version envelope.
  Future<void> _write(String name, String data) => backend.write(
    name,
    '{"schemaVersion":${Migrations.currentVersion},"data":$data}',
  );
}
