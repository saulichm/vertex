/// File migrations (concept 10.10).
///
/// Every file carries `{"schemaVersion": n, "data": …}`. [migrate]
/// lifts a loaded document to [currentVersion] through a chain of
/// functions: `migrateV1ToV2` … An unknown newer version returns `null`
/// (the caller uses defaults), as does a missing envelope.
abstract final class Migrations {
  /// Current schema version.
  static const int currentVersion = 1;

  /// `true` if a newer app version wrote [envelope]. Such a document
  /// is not damaged; the caller leaves it untouched.
  static bool isNewer(Map<String, Object?> envelope) {
    final version = envelope['schemaVersion'];
    return version is int && version > currentVersion;
  }

  /// Migrates [envelope] and returns the `data` object.
  ///
  /// Returns `null` if the document is unusable.
  static Map<String, Object?>? migrate(Map<String, Object?> envelope) {
    final version = envelope['schemaVersion'];
    if (version is! int) return null;
    if (version > currentVersion) return null;
    final data = envelope['data'];
    if (data is! Map<String, Object?>) return null;
    // Migration chain (v1 is the base, no steps yet):
    // for (var v = version; v < currentVersion; v++) data = _step(v, data);
    return data;
  }
}
