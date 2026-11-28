import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/app_shell.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/features/settings/appearance_choice.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/persistence.dart';
import 'package:vertex/state/settings.dart';

/// The first launch asks for the appearance before the app opens.
void main() {
  Future<ProviderContainer> pumpFirstLaunch(WidgetTester tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(
            const Settings(appearanceChosen: false),
          ),
        ],
        child: const VertexApp(locale: Locale('en')),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(AppearanceChoice)),
    );
  }

  final next = find.byKey(const ValueKey('appearance:continue'));

  Color background(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).first))
          .scaffoldBackgroundColor;

  testWidgets('shows the three options instead of the calculator', (
    tester,
  ) async {
    await pumpFirstLaunch(tester);
    expect(find.byType(AppShell), findsNothing);
    expect(find.text('System default'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    // Nothing is selected for the user.
    expect(find.byKey(const ValueKey('icon:check')), findsNothing);
  });

  testWidgets('"Continue" needs a choice', (tester) async {
    final container = await pumpFirstLaunch(tester);
    await tester.tap(next);
    await tester.pump();
    expect(find.byType(AppearanceChoice), findsOneWidget);
    expect(container.read(settingsProvider).appearanceChosen, isFalse);
  });

  testWidgets('an option applies at once, "Continue" opens the app', (
    tester,
  ) async {
    final container = await pumpFirstLaunch(tester);
    expect(background(tester), VxColors.light.bg);
    await tester.tap(find.text('Dark'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(background(tester), VxColors.dark.bg);
    expect(find.byKey(const ValueKey('icon:check')), findsOneWidget);
    // Still the choice: another option can be tried.
    expect(find.byType(AppearanceChoice), findsOneWidget);
    expect(container.read(settingsProvider).appearanceChosen, isFalse);

    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppearanceChoice), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    final settings = container.read(settingsProvider);
    expect(settings.theme, ThemePreference.dark);
    expect(settings.appearanceChosen, isTrue);
    expect(background(tester), VxColors.dark.bg);
  });

  testWidgets('hardware keys do not type into the calculator behind it', (
    tester,
  ) async {
    final container = await pumpFirstLaunch(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump();
    expect(container.read(calculatorEditorProvider).root.isEmpty, isTrue);
  });

  testWidgets('a launch with a chosen appearance opens the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    expect(find.byType(AppearanceChoice), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
  });
}
