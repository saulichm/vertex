import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/deck_page.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';

import '../test_harness.dart';

/// Haptics per concept 9.10, recorded on the plugin channel.
void main() {
  final played = <String>[];
  const channel = MethodChannel('haptic_feedback');

  setUp(() {
    played.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'canVibrate') return true;
          played.add(call.method);
          return null;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets('caret drag: one selection per real step, none at the end', (
    tester,
  ) async {
    await pumpVxFrame(
      tester,
      const Center(child: SizedBox(width: 300, child: MathEditorView())),
    );
    final editor = containerOf(tester).read(calculatorEditorProvider.notifier);
    editor.handleAction(const InsertCharAction('1'));
    editor.handleAction(const InsertCharAction('2'));
    await settle(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(MathView).first),
    );
    await gesture.moveBy(const Offset(25, 0));
    await settle(tester);
    played.clear();
    // The caret is at the end of the row: five steps that move nothing.
    await gesture.moveBy(const Offset(14 * 5.0, 0));
    await settle(tester);
    expect(played, isEmpty);
    await gesture.moveBy(const Offset(-14, 0));
    await settle(tester);
    expect(played, ['selection']);
    await gesture.up();
    await tester.pump();
  });

  testWidgets('SHIFT, STO and the picker close key give light feedback', (
    tester,
  ) async {
    await pumpVxFrame(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: VertexKeypad.full(),
      ),
    );
    for (final id in ['key:shift', 'key:shift', 'key:sto', 'letter:close']) {
      played.clear();
      await tester.tap(find.byKey(ValueKey(id)));
      await settle(tester);
      expect(played, ['light'], reason: id);
    }
  });

  testWidgets('a deck swipe snaps with selection, a tab tap only once', (
    tester,
  ) async {
    await pumpVxFrame(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: VertexKeypad.full(),
      ),
    );
    final container = containerOf(tester);
    played.clear();
    await tester.drag(
      find.byKey(const ValueKey('key:sin')),
      const Offset(-300, 0),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(container.read(deckPageProvider), 1);
    expect(played, ['selection']);
    // Back to Basic, then jump two pages by tab: light from the tab only.
    await tester.tap(find.byKey(const ValueKey('tab:std')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    played.clear();
    final pages = <int>[];
    container.listen(deckPageProvider, (_, next) => pages.add(next));
    await tester.tap(find.byKey(const ValueKey('tab:more')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester);
    expect(pages, [2]);
    expect(played, ['light']);
  });
}
