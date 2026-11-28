import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Text pages follow the system text size up to 2.0; keypad, display
/// and graph stay at 1.3 (concept 9.3).
void main() {
  Future<void> pumpApp(WidgetTester tester, Size size, double scale) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: VertexApp(
          locale: const Locale('en'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  double scaleAt(WidgetTester tester, Finder finder) =>
      MediaQuery.textScalerOf(tester.element(finder)).scale(10) / 10;

  Finder inSettings(FinderBase<Element> matching) =>
      find.descendant(of: find.byType(SettingsPage), matching: matching);

  for (final size in const [Size(320, 568), Size(568, 320), Size(390, 844)]) {
    testWidgets('$size: pages at 2.0, keypad at 1.3, no overflow', (
      tester,
    ) async {
      await pumpApp(tester, size, 3.0);
      expect(scaleAt(tester, find.byType(VertexKeypad).first), 1.3);
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .read(workspaceProvider.notifier)
        ..defineFunction('f', MathRow(const [CharNode('x')]))
        ..defineVariable(
          'a',
          MathRow(const [CharNode('5')]),
          RationalValue.fromInt(5),
        );

      await tester.tap(find.text('ƒ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final library = find.descendant(
        of: find.byType(LibrarySheet),
        matching: find.text('Library'),
      );
      expect(scaleAt(tester, library), 2.0);
      final variables = find.descendant(
        of: find.byType(LibrarySheet),
        matching: find.text('Variables'),
      );
      expect(scaleAt(tester, variables), 1.3, reason: 'fixed-height segment');
      await tester.tap(variables);
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.descendant(
          of: find.byType(LibrarySheet),
          matching: find.byKey(const ValueKey('icon:gear')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(scaleAt(tester, inSettings(find.text('Settings'))), 2.0);
      final list = inSettings(find.byType(ListView));
      final about = inSettings(find.text('About Vertex'));
      for (var i = 0; i < 30 && about.evaluate().isEmpty; i++) {
        await tester.drag(list.first, const Offset(0, -200));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      await tester.ensureVisible(about);
      await tester.pump();
      await tester.tap(about);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(inSettings(find.text('Privacy')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(scaleAt(tester, inSettings(find.text('Privacy'))), 2.0);
    });
  }
}
