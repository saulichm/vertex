import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/mounted_keypads.dart';
import 'package:vertex/l10n/src/app_localizations.dart';

/// Pumps [child] with ProviderScope, Material and l10n (with settle).
Future<void> pumpVx(WidgetTester tester, Widget child, {Locale? locale}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // As in the app: messages float above the keypad.
        builder: (context, child) => KeypadSnackbarInset(child: child!),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps [child] without settle (for blinking views).
///
/// [MathEditorView] always keeps a blink timer active; `pumpAndSettle`
/// would never terminate. Callers keep pumping deliberately.
Future<void> pumpVxFrame(
  WidgetTester tester,
  Widget child, {
  Locale? locale,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // As in the app: messages float above the keypad.
        builder: (context, child) => KeypadSnackbarInset(child: child!),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump();
}

/// ProviderContainer of the pumped tree.
ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
