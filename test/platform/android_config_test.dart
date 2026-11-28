import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/data/json_store.dart';
import 'package:vertex/data/repositories.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

/// Checks of the Android platform files that no build step verifies.
void main() {
  const res = 'android/app/src/main/res';

  String hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}'
          .toUpperCase();

  String launchColor(String folder) {
    final xml = File('$res/$folder/launch_colors.xml').readAsStringSync();
    final match = RegExp(
      r'<color name="launch_background">(#[0-9A-Fa-f]{6})</color>',
    ).firstMatch(xml);
    expect(match, isNotNull, reason: folder);
    return match!.group(1)!.toUpperCase();
  }

  group('launch theme', () {
    test('has a dark variant', () {
      final night = File('$res/values-night/styles.xml').readAsStringSync();
      expect(night, contains('name="LaunchTheme"'));
      expect(night, contains('name="NormalTheme"'));
      expect(night, contains('Theme.Black.NoTitleBar'));
    });

    test('uses the app background in light and dark', () {
      expect(launchColor('values'), hex(VxColors.light.bg));
      expect(launchColor('values-night'), hex(VxColors.dark.bg));
    });

    // The Flutter view holds the focus, so Android would frame the whole
    // window once a hardware key is pressed.
    test('turns the system focus highlight off in light and dark', () {
      for (final folder in ['values', 'values-night']) {
        final xml = File('$res/$folder/styles.xml').readAsStringSync();
        final normal = xml.substring(xml.indexOf('name="NormalTheme"'));
        expect(
          normal,
          contains(
            '<item name="android:defaultFocusHighlightEnabled">false</item>',
          ),
          reason: folder,
        );
      }
    });
  });

  group('backup rules', () {
    Set<String> included(String xml) => {
      for (final match in RegExp(
        r'<include domain="file" path="([^"]+)" />',
      ).allMatches(xml))
        match.group(1)!,
    };

    test('include exactly the documents the app writes', () async {
      // Whatever the repositories save is what a backup has to contain.
      final backend = MemoryStoreBackend();
      final store = JsonStore(backend);
      JsonRepositories.settings(store).save(const Settings());
      JsonRepositories.workspace(store).save(Workspace.empty);
      JsonRepositories.history(store).save(HistoryState());
      await store.flush();
      final documents = {
        for (final name in backend.documents.keys) '$name.json',
      };
      expect(documents, hasLength(3));

      final extraction = File('$res/xml/data_extraction_rules.xml')
          .readAsStringSync();
      final cloud = extraction.substring(
        extraction.indexOf('<cloud-backup>'),
        extraction.indexOf('</cloud-backup>'),
      );
      final transfer = extraction.substring(
        extraction.indexOf('<device-transfer>'),
        extraction.indexOf('</device-transfer>'),
      );
      expect(included(cloud), documents);
      expect(included(transfer), documents);
      expect(
        included(File('$res/xml/backup_rules.xml').readAsStringSync()),
        documents,
      );
    });

    test('are referenced by the manifest', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:allowBackup="true"'));
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      expect(
        manifest,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
    });
  });

  group('release signing', () {
    // The passwords need not sit inside the checkout: the build also
    // looks in a folder `secrets` next to the repository, and so do the
    // script and the release notes.
    test(
      'the key settings are found in android/ or next to the repository',
      () {
        final gradle = File('android/app/build.gradle.kts').readAsStringSync();
        expect(gradle, contains('rootProject.file("key.properties")'));
        expect(
          gradle,
          contains('rootProject.file("../../secrets/key.properties")'),
        );
        expect(
          File('scripts/install_android.sh').readAsStringSync(),
          contains('../secrets/key.properties'),
        );
        expect(
          File('docs/releasing.md').readAsStringSync(),
          contains('`secrets/key.properties`'),
        );
      },
    );

    // The behavior itself only shows in a Gradle build; this keeps the
    // switch name in the build file, the script and the release notes together.
    const property = 'allowDebugSigning';

    test('the debug key needs the explicit switch everywhere', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('gradleProperty("$property")'));
      expect(
        gradle,
        contains('"packageRelease" in names && !allowDebugSigning'),
      );
      for (final path in ['scripts/install_android.sh', 'docs/releasing.md']) {
        expect(
          File(path).readAsStringSync(),
          contains('ORG_GRADLE_PROJECT_$property=true'),
          reason: path,
        );
      }
    });
  });

  test('the launcher icon is adaptive only', () {
    // From API 26, the minimum, Android never picks a density PNG.
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('minSdk = 26'));
    expect(File('$res/mipmap-anydpi-v26/ic_launcher.xml').existsSync(), isTrue);
    final folders = Directory(res).listSync().whereType<Directory>().map(
      (folder) => folder.uri.pathSegments.lastWhere((part) => part.isNotEmpty),
    );
    expect(
      folders.where((name) => RegExp(r'^mipmap-\w*dpi$').hasMatch(name)),
      isEmpty,
    );
  });
}
