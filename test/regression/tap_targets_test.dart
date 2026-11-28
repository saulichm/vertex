import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/widgets/vx_sheet.dart';
import 'package:vertex/design/widgets/vx_snackbar.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

/// Tap areas of at least 44 dp around controls that look smaller.
void main() {
  Size tapArea(WidgetTester tester, Finder of) => tester.getSize(
    find.ancestor(of: of, matching: find.byType(GestureDetector)).first,
  );

  void expectTarget(Size size, {bool width = true}) {
    expect(size.height, greaterThanOrEqualTo(44));
    if (width) expect(size.width, greaterThanOrEqualTo(44));
  }

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('top bar chips, segments and the history toggle', (tester) async {
    await pumpApp(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    expectTarget(tapArea(tester, find.text('DEG')));
    expectTarget(tapArea(tester, find.text('Graph')));
    expectTarget(tapArea(tester, find.text('Calculator')));
    expectTarget(tapArea(tester, find.textContaining('Show history')));
    container.read(settingsProvider.notifier).setDisplayBase(16);
    await tester.pump();
    expectTarget(tapArea(tester, find.text('HEX')));

    // The look stays: the segment track is still 32 dp high, and the
    // toggle row does not push the display down.
    final toggle = tester.getRect(
      find
          .ancestor(
            of: find.textContaining('Show history'),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    final text = tester.getRect(find.textContaining('Show history'));
    expect(text.center.dy - toggle.top, closeTo(14, 0.5));

    // A tap in the lower part of the tap area opens the history.
    await tester.tapAt(Offset(toggle.center.dx, toggle.top + 38));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets('library segments and settings stepper', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expectTarget(
      tapArea(
        tester,
        find.descendant(
          of: find.byType(LibrarySheet),
          matching: find.text('Variables'),
        ),
      ),
    );
    await tester.tap(
      find.descendant(
        of: find.byType(LibrarySheet),
        matching: find.byKey(const ValueKey('icon:gear')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    ProviderScope.containerOf(tester.element(find.byType(SettingsPage)))
        .read(settingsProvider.notifier)
        .setFormatMode(NumberFormatMode.fix);
    await tester.pump();
    for (final icon in ['icon:minus', 'icon:plus']) {
      expectTarget(
        tapArea(
          tester,
          find.descendant(
            of: find.byType(SettingsPage),
            matching: find.byKey(ValueKey(icon)),
          ),
        ),
      );
    }
  });

  testWidgets('sheet handle reacts over the full width', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpVx(tester, const SizedBox());
    VxSheet.show<void>(
      context: tester.element(find.byType(Scaffold)),
      detent: 0.5,
      builder: (context) => const Text('sheet'),
    );
    await tester.pumpAndSettle();
    // Far left of the handle row, well away from the 36 dp grip.
    await tester.dragFrom(
      const Offset(20, 844 * 0.5 + 12),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsNothing);
  });

  testWidgets('snackbar: the trailing area is the action, a near miss '
      'does not dismiss', (tester) async {
    var undone = 0;
    await pumpVx(tester, const SizedBox());
    void show() => VxSnackbar.show(
      tester.element(find.byType(Scaffold)),
      text: 'History cleared',
      actionLabel: 'Undo',
      onAction: () => undone++,
    );
    show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final action = tester.getRect(find.byKey(const ValueKey('snackbarAction')));
    expect(action.height, greaterThanOrEqualTo(44));
    expect(action.width, greaterThanOrEqualTo(44));
    // Near miss on the message text: the pill stays.
    await tester.tap(find.text('History cleared'));
    await tester.pump();
    expect(find.text('Undo'), findsOneWidget);
    // Top right corner of the action area, away from the label.
    await tester.tapAt(action.topRight + const Offset(-3, 3));
    await tester.pump();
    expect(undone, 1);
    expect(find.text('Undo'), findsNothing);

    // Without an action a tap still hides the message.
    VxSnackbar.show(tester.element(find.byType(Scaffold)), text: 'Copied');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Copied'));
    await tester.pump();
    expect(find.text('Copied'), findsNothing);
  });
}
