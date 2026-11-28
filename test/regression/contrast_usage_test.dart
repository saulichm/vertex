import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Informative texts use `text2` (≥ 4.5:1); `text3` is only for
/// decoration (concept 10.13).
void main() {
  Color colorOf(WidgetTester tester, Finder text) =>
      tester.widget<Text>(text).style!.color!;

  testWidgets('settings titles, empty states, timestamps and captions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final context = tester.element(find.byType(Scaffold).first);
    final colors = VxColors.of(context);
    final container = ProviderScope.containerOf(context);

    // Number system captions.
    container.read(settingsProvider.notifier).setDisplayBase(16);
    await tester.pump();
    expect(colorOf(tester, find.text('OCT')), colors.text2);
    container.read(settingsProvider.notifier).setDisplayBase(10);

    // Library: empty state and time of change.
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      colorOf(tester, find.text('No functions defined yet.')),
      colors.text2,
    );
    container
        .read(workspaceProvider.notifier)
        .defineVariable(
          'a',
          MathRow(const [CharNode('5')]),
          RationalValue.fromInt(5),
        );
    await tester.tap(find.text('Variables'));
    await tester.pump();
    expect(colorOf(tester, find.textContaining('Updated')), colors.text2);

    // Settings: group titles and the off switch.
    await tester.tap(
      find.descendant(
        of: find.byType(LibrarySheet),
        matching: find.byKey(const ValueKey('icon:gear')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(colorOf(tester, find.text('APPEARANCE')), colors.text2);
    final offSwitch = find
        .descendant(
          of: find.byType(SettingsPage),
          matching: find.byWidgetPredicate(
            (w) =>
                w is AnimatedContainer &&
                (w.decoration as BoxDecoration?)?.color == colors.surface3,
          ),
        )
        .first;
    final decoration =
        tester.widget<AnimatedContainer>(offSwitch).decoration!
            as BoxDecoration;
    expect((decoration.border! as Border).top.color, colors.text2);
  });
}
