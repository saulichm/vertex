import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The folders of `lib/` and what each of them may import, from the top
/// of the app to the bottom. A folder only imports from folders listed
/// for it; everything else is a layering error.
///
/// Top to bottom:
///
/// - `main`: the entry point (`lib/main.dart`).
/// - `app`: shell, wires the features together.
/// - `features/*`: one screen each; `features/shared` holds what several
///   of them use.
/// - `keypad`, `math_editor`, `graph_render`: the widgets the features
///   are built from, on top of the state.
/// - `state`: providers and notifiers.
/// - `data`: persistence.
/// - `math_render`: typesetting of formulas, knows no state.
/// - `model`: plain value classes.
/// - `design`: tokens, colors, shared widgets, device helpers.
/// - `l10n`: generated texts.
const Map<String, Set<String>> allowedImports = {
  'main': {'app', 'state', 'data'},
  'app': {
    'features/calculator',
    'features/graph',
    'features/library',
    'features/settings',
    'keypad',
    'state',
    'math_render',
    'design',
    'l10n',
  },
  'features/calculator': {..._forFeatures, 'math_editor', 'graph_render'},
  'features/graph': {..._forFeatures, 'math_editor', 'graph_render', 'model'},
  'features/library': {..._forFeatures, 'math_editor'},
  'features/table': {
    'features/shared',
    'keypad',
    'graph_render',
    'state',
    'model',
    'design',
    'l10n',
  },
  'features/settings': {'state', 'design', 'l10n'},
  'features/shared': {'l10n'},
  'keypad': {'state', 'math_render', 'design', 'l10n'},
  'math_editor': {'state', 'math_render', 'design', 'l10n'},
  'graph_render': {'state', 'math_render', 'model', 'design'},
  'state': {'data', 'model', 'design'},
  'data': {'model'},
  'math_render': {'design'},
  'model': {},
  'design': {},
  'l10n': {},
};

/// What most features are built from.
const Set<String> _forFeatures = {
  'features/shared',
  'keypad',
  'state',
  'math_render',
  'design',
  'l10n',
};

/// One feature opening another (navigation). The only imports between
/// features, apart from `features/shared`.
const Set<(String from, String to)> navigation = {
  ('features/calculator', 'features/table'),
  ('features/graph', 'features/table'),
  ('features/library', 'features/settings'),
};

/// Folder of the file [path] (relative to the repository root, below
/// `lib/`): the first directory, two levels for `features`.
String folderOf(String path) {
  final parts = path.split('/');
  if (parts.length == 2) return 'main';
  if (parts[1] == 'features' && parts.length > 3) return 'features/${parts[2]}';
  return parts[1];
}

/// Normalizes `a/b/../c` to `a/c`; keeps leading `..` that leave the root.
String normalize(String path) {
  final out = <String>[];
  for (final part in path.split('/')) {
    if (part == '.' || part.isEmpty) continue;
    if (part == '..' && out.isNotEmpty && out.last != '..') {
      out.removeLast();
    } else {
      out.add(part);
    }
  }
  return out.join('/');
}

typedef Import = ({String file, String target, int line});

/// All imports and exports of the files in `lib/` that point into the
/// app itself, with the target as a path from the repository root.
List<Import> readImports() {
  final directive = RegExp(r'''^(?:import|export)\s+['"]([^'"]+)['"]''');
  final imports = <Import>[];
  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    final path = file.path.replaceAll(r'\', '/');
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final uri = directive.firstMatch(lines[i])?.group(1);
      if (uri == null) continue;
      final String target;
      if (uri.startsWith('package:vertex/')) {
        target = 'lib/${uri.substring('package:vertex/'.length)}';
      } else if (uri.contains(':')) {
        continue;
      } else {
        final directory = path.substring(0, path.lastIndexOf('/'));
        target = normalize('$directory/$uri');
      }
      imports.add((file: path, target: target, line: i + 1));
    }
  }
  return imports;
}

void main() {
  final imports = readImports();

  /// Folder → folders it imports from, with one example each.
  final uses = <String, Map<String, Import>>{};
  for (final import in imports) {
    if (!import.target.startsWith('lib/')) continue;
    final from = folderOf(import.file);
    final to = folderOf(import.target);
    if (from != to) {
      uses.putIfAbsent(from, () => {}).putIfAbsent(to, () => import);
    }
  }

  test('there are imports to check', () {
    expect(imports.length, greaterThan(200));
    expect(uses.keys, containsAll(['app', 'state', 'keypad']));
  });

  test('no relative import climbs above lib/', () {
    final outside = [
      for (final import in imports)
        if (!import.target.startsWith('lib/'))
          '${import.file}:${import.line} resolves to ${import.target}',
    ];
    expect(outside, isEmpty);
  });

  test('every folder of lib/ has its place in the layering', () {
    final folders = {
      for (final import in imports) folderOf(import.file),
      for (final import in imports)
        if (import.target.startsWith('lib/')) folderOf(import.target),
    };
    expect(folders.difference(allowedImports.keys.toSet()), isEmpty);
  });

  test('folders only import what the layering allows', () {
    final violations = <String>[];
    uses.forEach((from, targets) {
      targets.forEach((to, example) {
        final ok =
            (allowedImports[from]?.contains(to) ?? false) ||
            navigation.contains((from, to));
        if (!ok) {
          violations.add(
            '$from -> $to (${example.file}:${example.line} imports '
            '${example.target})',
          );
        }
      });
    });
    expect(violations, isEmpty);
  });

  test('features import each other only for navigation', () {
    for (final entry in allowedImports.entries) {
      if (!entry.key.startsWith('features/')) continue;
      final others = entry.value.where(
        (to) => to.startsWith('features/') && to != 'features/shared',
      );
      expect(others, isEmpty, reason: '${entry.key}: list it in navigation');
    }
    for (final (from, to) in navigation) {
      expect(from, startsWith('features/'));
      expect(to, startsWith('features/'));
    }
  });

  test('the allow-list holds nothing that is not used', () {
    final unused = <String>[
      for (final entry in allowedImports.entries)
        for (final to in entry.value)
          if (!(uses[entry.key]?.containsKey(to) ?? false))
            '${entry.key} -> $to',
      for (final (from, to) in navigation)
        if (!(uses[from]?.containsKey(to) ?? false)) '$from -> $to',
    ];
    expect(unused, isEmpty);
  });

  test('there is no cycle between folders', () {
    final cycles = <String>[];
    final done = <String>{};
    void visit(String folder, List<String> path) {
      final at = path.indexOf(folder);
      if (at >= 0) {
        cycles.add([...path.sublist(at), folder].join(' -> '));
        return;
      }
      if (done.contains(folder)) return;
      for (final next in uses[folder]?.keys ?? const <String>[]) {
        visit(next, [...path, folder]);
      }
      done.add(folder);
    }

    for (final folder in uses.keys) {
      visit(folder, const []);
    }
    expect(cycles, isEmpty);
  });

  test('the allowed imports themselves point one way', () {
    // The order of [allowedImports] is the layering: a folder only
    // lists folders that come after it.
    final order = allowedImports.keys.toList();
    for (final entry in allowedImports.entries) {
      for (final to in entry.value) {
        expect(
          order.indexOf(to),
          greaterThan(order.indexOf(entry.key)),
          reason: '${entry.key} -> $to points upwards',
        );
      }
    }
    for (final (from, to) in navigation) {
      expect(allowedImports[to], isNot(contains(from)));
      expect(navigation, isNot(contains((to, from))));
    }
  });
}
