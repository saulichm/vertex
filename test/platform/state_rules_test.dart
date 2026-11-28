import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rules for the state layer that the analyzer does not check, read from
/// the sources of `lib/`.
void main() {
  final sources = {
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')))
      file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
  };

  test('there are sources to check', () {
    expect(sources.keys, contains('lib/state/workspace.dart'));
    expect(sources.length, greaterThan(50));
  });

  test('a notifier changes its own state only: nobody assigns the state '
      'of a notifier it has read', () {
    // `ref.read(xProvider.notifier).state = …`, also across a line break.
    final foreignWrite = RegExp(r'\.notifier\)\s*\.state\s*(=[^=]|\+\+|--)');
    final offenders = [
      for (final entry in sources.entries)
        if (foreignWrite.hasMatch(entry.value)) entry.key,
    ];
    expect(offenders, isEmpty);
  });

  test('definitions are written through WorkspaceNotifier.define only', () {
    // The unchecked writes behind it are for tests.
    final rawWrite = RegExp(r'\.(defineVariable|defineFunction)\(');
    final offenders = [
      for (final entry in sources.entries)
        if (entry.key != 'lib/state/workspace.dart' &&
            rawWrite.hasMatch(entry.value))
          entry.key,
    ];
    expect(offenders, isEmpty);
  });

  test('new names for definitions come from one place', () {
    // Falling back to a fixed name when none is free would replace an
    // existing definition.
    final fallback = RegExp(r'ProposalOrder\s*\.\s*first\b');
    final offenders = [
      for (final entry in sources.entries)
        if (fallback.hasMatch(entry.value)) entry.key,
    ];
    expect(offenders, isEmpty);
  });
}
