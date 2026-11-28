import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks of the CI configuration that only show up on the CI itself.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('the CI workflow only gets read access', () {
    final ci = read('.github/workflows/ci.yaml');
    expect(
      ci,
      contains(RegExp(r'^permissions:\n  contents: read$', multiLine: true)),
    );
    // No job widens the permissions again.
    expect('permissions:'.allMatches(ci), hasLength(1));
  });

  test('all CI definitions pin the same Flutter version', () {
    final versions = {
      for (final match in RegExp(
        r'(?:FLUTTER_VERSION|flutter): (\d+\.\d+\.\d+)',
      ).allMatches(read('.github/workflows/ci.yaml') + read('codemagic.yaml')))
        match.group(1),
    };
    expect(versions, hasLength(1));
  });

  test('the signed iOS workflows analyze and test before building', () {
    final codemagic = read('codemagic.yaml');
    for (final workflow in ['ios-adhoc', 'ios-appstore']) {
      final start = codemagic.indexOf('\n  $workflow:');
      expect(start, isNonNegative, reason: workflow);
      final end = codemagic.indexOf('\n\n', start + 1);
      final body = codemagic.substring(start, end);
      final check = body.indexOf('- *analyze_and_test');
      final build = body.indexOf('- *build_ipa');
      expect(check, isNonNegative, reason: workflow);
      expect(build, greaterThan(check), reason: workflow);
    }
  });
}
