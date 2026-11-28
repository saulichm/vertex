import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/colors.dart';

void main() {
  /// Pumps without settle (the input caret blinks permanently).
  Future<void> pumpApp(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    Locale? locale,
  }) async {
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(ProviderScope(child: VertexApp(locale: locale)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('starts light with both tabs', (tester) async {
    await pumpApp(tester);
    expect(find.text('Calculator'), findsOneWidget);
    expect(find.text('Graph'), findsOneWidget);
    expect(find.text('DEG'), findsOneWidget);
    final lightContext = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(lightContext).scaffoldBackgroundColor, VxColors.light.bg);
  });

  testWidgets('starts dark with a dark background', (tester) async {
    await pumpApp(tester, brightness: Brightness.dark);
    expect(find.text('Calculator'), findsOneWidget);
    final darkContext = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(darkContext).scaffoldBackgroundColor, VxColors.dark.bg);
  });

  testWidgets('English labels', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    expect(find.text('Calculator'), findsOneWidget);
    expect(find.text('Graph'), findsOneWidget);
    // The calculator is real (M4): keypad and examples instead of placeholders.
    expect(find.text('Basic'), findsOneWidget);
    expect(find.text('Bases'), findsOneWidget);
    expect(find.text('='), findsOneWidget);
  });

  testWidgets('segment switches between calculator and graph', (tester) async {
    await pumpApp(tester);
    expect(find.text('='), findsOneWidget);
    await tester.tap(find.text('Graph').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('icon:home')), findsOneWidget);
    expect(find.byKey(const ValueKey('icon:more')), findsOneWidget);
    await tester.tap(find.text('Calculator').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('='), findsOneWidget);
  });

  testWidgets('DEG chip switches to RAD', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('DEG'));
    await tester.pump();
    expect(find.text('RAD'), findsOneWidget);
  });
}
