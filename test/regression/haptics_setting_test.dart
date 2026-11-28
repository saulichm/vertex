import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/haptics.dart';
import 'package:vertex/state/persistence.dart';
import 'package:vertex/state/settings.dart';

/// The setting "Haptic feedback" must reach [VxHaptics.enabled].
void main() {
  tearDown(() => VxHaptics.enabled = true);

  testWidgets('a change of the setting switches haptics', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    expect(VxHaptics.enabled, isTrue);
    container.read(settingsProvider.notifier).setHaptics(false);
    await tester.pump();
    expect(VxHaptics.enabled, isFalse);
    container.read(settingsProvider.notifier).setHaptics(true);
    await tester.pump();
    expect(VxHaptics.enabled, isTrue);
  });

  testWidgets('the stored setting applies at startup', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(
            const Settings(haptics: false),
          ),
        ],
        child: const VertexApp(locale: Locale('en')),
      ),
    );
    await tester.pump();
    expect(VxHaptics.enabled, isFalse);
  });
}
