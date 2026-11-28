import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/keypad/vx_key.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

void main() {
  Future<Offset> centerOf(WidgetTester tester, String id) async =>
      tester.getCenter(find.byKey(ValueKey('tkey:$id')));

  Future<void> pumpKey(
    WidgetTester tester, {
    required KeySpec spec,
    KeyTrigger trigger = KeyTrigger.down,
    void Function(KeyAction action)? onAction,
    VoidCallback? onTap,
  }) => pumpVx(
    tester,
    Center(
      child: SizedBox(
        width: 120,
        height: 64,
        child: VxKey(
          key: ValueKey('tkey:${spec.id}'),
          spec: spec,
          trigger: trigger,
          onAction: onAction,
          onTap: onTap,
        ),
      ),
    ),
  );

  group('triggering', () {
    testWidgets('a down key fires on pointer down', (tester) async {
      final actions = <KeyAction>[];
      await pumpKey(
        tester,
        spec: const KeySpec(
          id: 'd1',
          label: KeyLabel.text('1'),
          action: InsertCharAction('1'),
        ),
        onAction: actions.add,
      );
      final gesture = await tester.startGesture(await centerOf(tester, 'd1'));
      expect(actions, [const InsertCharAction('1')]);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(actions, [const InsertCharAction('1')]);
    });

    testWidgets('a tap-up key only fires on release', (tester) async {
      final actions = <KeyAction>[];
      await pumpKey(
        tester,
        trigger: KeyTrigger.tapUp,
        spec: const KeySpec(
          id: 'sin',
          label: KeyLabel.text('sin'),
          action: FuncAction(BuiltinRef('sin')),
          kind: KeyKind.ghost,
        ),
        onAction: actions.add,
      );
      final gesture = await tester.startGesture(await centerOf(tester, 'sin'));
      expect(actions, isEmpty);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(actions, [const FuncAction(BuiltinRef('sin'))]);
    });

    testWidgets('tap up cancels after > 12 dp', (tester) async {
      final actions = <KeyAction>[];
      await pumpKey(
        tester,
        trigger: KeyTrigger.tapUp,
        spec: const KeySpec(
          id: 'sin',
          label: KeyLabel.text('sin'),
          action: FuncAction(BuiltinRef('sin')),
          kind: KeyKind.ghost,
        ),
        onAction: actions.add,
      );
      final gesture = await tester.startGesture(await centerOf(tester, 'sin'));
      await gesture.moveBy(const Offset(20, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(actions, isEmpty);
    });

    testWidgets('tap up fires with a small drift (≤ 12 dp)', (tester) async {
      final actions = <KeyAction>[];
      await pumpKey(
        tester,
        trigger: KeyTrigger.tapUp,
        spec: const KeySpec(
          id: 'sin',
          label: KeyLabel.text('sin'),
          action: FuncAction(BuiltinRef('sin')),
          kind: KeyKind.ghost,
        ),
        onAction: actions.add,
      );
      final gesture = await tester.startGesture(await centerOf(tester, 'sin'));
      await gesture.moveBy(const Offset(8, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(actions, [const FuncAction(BuiltinRef('sin'))]);
    });

    testWidgets('a disabled key does not fire', (tester) async {
      var tapped = false;
      await pumpKey(
        tester,
        spec: const KeySpec(
          id: 'x',
          label: KeyLabel.text('x'),
          action: InsertCharAction('x'),
          enabled: false,
        ),
        onAction: (_) => tapped = true,
      );
      await tester.tap(find.byKey(const ValueKey('tkey:x')));
      await tester.pumpAndSettle();
      expect(tapped, isFalse);
    });

    testWidgets('a special key without an action calls onTap', (tester) async {
      var tapped = false;
      await pumpKey(
        tester,
        trigger: KeyTrigger.tapUp,
        spec: const KeySpec(
          id: 'az',
          label: KeyLabel.text('A–Z'),
          kind: KeyKind.ghost,
        ),
        onTap: () => tapped = true,
      );
      await tester.tap(find.byKey(const ValueKey('tkey:az')));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });

  group('repeat', () {
    testWidgets('⌫ repeats after 400 ms at 12/s', (tester) async {
      var count = 0;
      await pumpKey(
        tester,
        spec: const KeySpec(
          id: 'backspace',
          label: KeyLabel.text('⌫'),
          action: BackspaceAction(),
          repeat: true,
        ),
        onAction: (_) => count++,
      );
      final gesture = await tester.startGesture(
        await centerOf(tester, 'backspace'),
      );
      expect(count, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(count, 1);
      await tester.pump(const Duration(milliseconds: 200));
      // 400 ms mark: first repeat + the period is running (the first
      // period tick may fall into the window).
      expect(count, inInclusiveRange(2, 3));
      await tester.pump(const Duration(milliseconds: 500));
      // 500 ms at 12/s ≈ 6 more.
      expect(count, inInclusiveRange(6, 10));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 500));
      final stopped = count;
      await tester.pump(const Duration(milliseconds: 500));
      expect(count, stopped);
    });

    testWidgets('repeat speeds up to 24/s after 1.5 s', (tester) async {
      var count = 0;
      await pumpKey(
        tester,
        spec: const KeySpec(
          id: 'backspace',
          label: KeyLabel.text('⌫'),
          action: BackspaceAction(),
          repeat: true,
        ),
        onAction: (_) => count++,
      );
      final gesture = await tester.startGesture(
        await centerOf(tester, 'backspace'),
      );
      await tester.pump(const Duration(milliseconds: 1500));
      final slow = count;
      // Slow phase: 1 + ~13 repeats.
      expect(slow, inInclusiveRange(10, 17));
      await tester.pump(const Duration(milliseconds: 500));
      // 500 ms at 24/s ≈ 12 more.
      expect(count - slow, inInclusiveRange(9, 15));
      await gesture.up();
    });
  });
}
