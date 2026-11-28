/// Decoding of the JSON data that crosses the isolate boundary
/// (requests and results of the analysis). Every function throws a
/// [FormatException] for data of the wrong shape.
library;

import '../eval/environment.dart';

/// [value] as a JSON object (throws [FormatException]).
Map<String, Object?> jsonObject(Object? value, String what) {
  if (value is! Map) throw FormatException('$what: not an object');
  final object = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) throw FormatException('$what: key is not a string');
    object[key] = entry.value;
  }
  return object;
}

/// [value] as a map of JSON objects by name (throws [FormatException]).
Map<String, Map<String, Object?>> jsonObjects(Object? value, String what) => {
  for (final entry in jsonObject(value, what).entries)
    entry.key: jsonObject(entry.value, '$what.${entry.key}'),
};

/// [value] as a finite number (throws [FormatException]).
double jsonNumber(Object? value, String what) {
  if (value is! num || !value.isFinite) {
    throw FormatException('$what: not a finite number');
  }
  return value.toDouble();
}

/// [value] as a set of names, `null` if absent (throws
/// [FormatException]).
Set<String>? jsonNames(Object? value, String what) {
  if (value == null) return null;
  if (value is! List) throw FormatException('$what: not a list');
  final names = <String>{};
  for (final name in value) {
    if (name is! String) throw FormatException('$what: name is not a string');
    names.add(name);
  }
  return names;
}

/// The angle mode named [value] (throws [FormatException]).
AngleMode jsonAngleMode(Object? value) {
  for (final mode in AngleMode.values) {
    if (mode.name == value) return mode;
  }
  throw FormatException('angle: unknown mode "$value"');
}
