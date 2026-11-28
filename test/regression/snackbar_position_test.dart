import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/widgets/vx_snackbar.dart';
import 'package:vertex/features/library/definition_detail.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/keypad/key_toolbar.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// The snackbar only avoids a keypad the user can see.
void main() {
  const size = Size(390, 844);

  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
  }

  Future<Rect> show(WidgetTester tester, BuildContext context) async {
    VxSnackbar.show(context, text: 'Message');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return tester.getRect(find.text('Message'));
  }

  testWidgets('calculator: above the keypad', (tester) async {
    await pumpApp(tester);
    final rect = await show(
      tester,
      tester.element(find.byType(Scaffold).first),
    );
    final keypadTop = tester.getRect(find.byType(VertexKeypad).first).top;
    expect(rect.bottom, lessThan(keypadTop));
    expect(rect.bottom, greaterThan(keypadTop - 60));
  });

  testWidgets('graph: at the bottom edge (calculator keypad off stage)', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    container.read(activeAreaProvider.notifier).showGraph();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final rect = await show(
      tester,
      tester.element(find.byType(Scaffold).first),
    );
    expect(rect.bottom, greaterThan(size.height - 60));
  });

  testWidgets('library sheet: at the bottom edge (keypad under the sheet)', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final rect = await show(tester, tester.element(find.byType(LibrarySheet)));
    expect(rect.bottom, greaterThan(size.height - 60));
  });

  group('library detail', () {
    Future<void> openDetail(WidgetTester tester) async {
      final container = await pumpApp(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', MathRow(const [CharNode('x')]));
      await tester.tap(find.text('ƒ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('icon:caretRight')).first);
      await tester.pump();
    }

    // The keypad of the detail is given all the height below the input
    // and puts its keys at the bottom.
    testWidgets('above the keys, not above the free space over them', (
      tester,
    ) async {
      await openDetail(tester);
      final detail = find.byType(DefinitionDetail);
      final rect = await show(tester, tester.element(detail));
      final keypad = find.descendant(
        of: detail,
        matching: find.byType(VertexKeypad),
      );
      final keysTop = tester
          .getRect(
            find.descendant(of: detail, matching: find.byType(KeyToolbar)),
          )
          .top;
      expect(keysTop, greaterThan(tester.getRect(keypad).top + 60));
      expect(rect.bottom, lessThan(keysTop));
      expect(rect.bottom, greaterThan(keysTop - 60));
    });

    // The detail closes in the frame after the message is shown: the
    // list has no keypad to stay clear of.
    testWidgets('deleting leaves the message at the bottom edge', (
      tester,
    ) async {
      await openDetail(tester);
      await tester.tap(find.byKey(const ValueKey('icon:trash')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(DefinitionDetail), findsNothing);
      final rect = tester.getRect(find.text('Deleted “f(x)”'));
      expect(rect.bottom, greaterThan(size.height - 60));
    });
  });
}
