import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The store texts in `docs/store-listing.md` are pasted into the store
/// forms as they are, so their limits and their shape are checked here.
void main() {
  final listing = File('docs/store-listing.md').readAsStringSync();

  /// Content of the fenced block that follows the bold [title].
  String block(String title) {
    final start = listing.indexOf('**$title**');
    expect(start, isNonNegative, reason: title);
    final open = listing.indexOf('```text\n', start) + '```text\n'.length;
    return listing.substring(open, listing.indexOf('\n```', open));
  }

  test('texts stay within the store limits', () {
    expect(block('App Store keywords').length, lessThanOrEqualTo(100));
    expect(block('App Store keywords'), isNot(contains(' ')));
    expect(block('Play short description').length, lessThanOrEqualTo(80));
    expect(block('Description').length, lessThanOrEqualTo(4000));
  });

  test('paragraphs of pasted texts are not wrapped', () {
    // A wrapped paragraph shows as a line that does not end a sentence or
    // a bullet while the next line continues it.
    for (final title in ['Description', 'Notes for App Review']) {
      final lines = block(title).split('\n');
      for (var i = 0; i + 1 < lines.length; i++) {
        final line = lines[i];
        final next = lines[i + 1];
        if (line.isEmpty || next.isEmpty) continue;
        final heading = line == line.toUpperCase();
        final listItem = next.startsWith('•');
        expect(
          heading || listItem,
          isTrue,
          reason: '$title: "$line" continues on the next line',
        );
      }
    }
  });
}
