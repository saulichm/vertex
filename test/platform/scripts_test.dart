import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks of the helper scripts that work without a device.
void main() {
  test('scripts are executable and start with an interpreter line', () {
    final scripts = Directory('scripts').listSync().whereType<File>();
    expect(scripts, isNotEmpty);
    for (final script in scripts) {
      expect(
        script.readAsStringSync(),
        startsWith('#!/usr/bin/env '),
        reason: script.path,
      );
      if (!Platform.isWindows) {
        expect(script.statSync().mode & 0x40, isNonZero, reason: script.path);
      }
    }
  });

  test('the install script finds the application id portably', () async {
    final script = File('scripts/install_android.sh').readAsStringSync();
    // `grep -P` does not exist in the BSD grep of macOS.
    expect(script, isNot(contains(RegExp(r'grep -[a-zA-Z]*P'))));

    // The same sed call as in the script reads the id from the build file.
    final expression = RegExp(r"sed -n '(s/[^']+)'").firstMatch(script);
    expect(expression, isNotNull);
    final result = await Process.run('sed', [
      '-n',
      expression!.group(1)!,
      'android/app/build.gradle.kts',
    ]);
    expect((result.stdout as String).trim(), 'de.saulich.vertex');
  }, testOn: '!windows');

  test('the icon script also writes the website icon', () {
    expect(
      File('scripts/generate_app_icons.py').readAsStringSync(),
      contains('"site/icon.png"'),
    );
  });
}
