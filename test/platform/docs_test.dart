import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps the statements of the documents that can be checked in line with
/// the repository.
void main() {
  final concept = File('docs/vertex-concept.md').readAsStringSync();

  test('the repository tree in the concept names existing files', () {
    final start = concept.indexOf('```\nvertex/\n');
    expect(start, isNonNegative);
    final tree = concept.substring(start, concept.indexOf('\n```', start + 4));
    final roots = {
      'editor': 'packages/vertex_math/lib/src/editor',
      'foundation': 'packages/vertex_math/lib/src/foundation',
      'syntax': 'packages/vertex_math/lib/src/syntax',
      'number': 'packages/vertex_math/lib/src/number',
      'eval': 'packages/vertex_math/lib/src/eval',
      'analysis': 'packages/vertex_math/lib/src/analysis',
      'workspace': 'packages/vertex_math/lib/src/workspace',
      'app': 'lib/app',
      'design': 'lib/design',
      'math_render': 'lib/math_render',
      'math_editor': 'lib/math_editor',
      'keypad': 'lib/keypad',
      'graph_render': 'lib/graph_render',
      'calculator': 'lib/features/calculator',
      'graph': 'lib/features/graph',
      'library': 'lib/features/library',
      'table': 'lib/features/table',
      'settings': 'lib/features/settings',
      'shared': 'lib/features/shared',
      'state': 'lib/state',
      'data': 'lib/data',
      'model': 'lib/model',
      'l10n': 'lib/l10n',
    };
    var checked = 0;
    for (final line in tree.split('\n')) {
      final match = RegExp(r'── (\w+)/\s+\(([^)]*)\)').firstMatch(line);
      if (match == null) continue;
      final directory = roots[match.group(1)];
      if (directory == null) continue;
      for (final name in match.group(2)!.split(', ')) {
        if (name.endsWith('/')) {
          expect(
            Directory('$directory/$name').existsSync(),
            isTrue,
            reason: name,
          );
        } else if (name.contains('.')) {
          expect(File('$directory/$name').existsSync(), isTrue, reason: name);
        } else {
          continue;
        }
        checked++;
      }
    }
    expect(checked, greaterThan(120));
  });

  test('the repository tree names every folder of lib/', () {
    final start = concept.indexOf('```\nvertex/\n');
    final tree = concept.substring(start, concept.indexOf('\n```', start + 4));
    final lib = tree.substring(
      tree.indexOf('├── lib/'),
      tree.indexOf('├── assets/'),
    );
    final named = RegExp(r'── (\w+)/')
        .allMatches(lib)
        .map((m) => m.group(1)!)
        .toSet();
    final folders = <String>{
      for (final entity in Directory('lib').listSync())
        if (entity is Directory) entity.uri.pathSegments.reversed.skip(1).first,
      for (final entity in Directory('lib/features').listSync())
        if (entity is Directory) entity.uri.pathSegments.reversed.skip(1).first,
    };
    expect(folders.difference(named), isEmpty);
  });

  test('the dependency table names only packages that are used', () {
    final start = concept.indexOf('### 16.3 Dependencies');
    final table = concept.substring(
      start,
      concept.indexOf('\n\n', start + 30 + 40),
    );
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final names = RegExp(r'`([a-z_]+)`')
        .allMatches(table)
        .map((m) => m.group(1)!);
    expect(names, isNotEmpty);
    for (final name in names) {
      if (name == 'meta' || name == 'test') continue; // of vertex_math
      expect(
        pubspec,
        contains(RegExp('^  $name:', multiLine: true)),
        reason: name,
      );
    }
  });
}
