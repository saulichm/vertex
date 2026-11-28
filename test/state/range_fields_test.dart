import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/numeric_fields.dart';

void main() {
  ProviderContainer container() => ProviderContainer.test();

  group('RangeFieldsNotifier', () {
    test('digits and separator end up in the active field', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(rangeFieldsProvider.notifier);
      notifier.reset(['', '', '', '']);
      notifier.handleAction(const InsertCharAction('1'));
      notifier.handleAction(const InsertCharAction('2'));
      notifier.handleAction(const InsertCharAction(','));
      notifier.handleAction(const InsertCharAction('5'));
      expect(c.read(rangeFieldsProvider).fields[0], '12.5');
      // A second separator is ignored.
      notifier.handleAction(const InsertCharAction('.'));
      expect(c.read(rangeFieldsProvider).fields[0], '12.5');
    });

    test('minus toggles the sign', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(rangeFieldsProvider.notifier);
      notifier.reset(['3', '', '', '']);
      notifier.handleAction(const InsertCharAction('−'));
      expect(c.read(rangeFieldsProvider).fields[0], '-3');
      notifier.handleAction(const InsertCharAction('−'));
      expect(c.read(rangeFieldsProvider).fields[0], '3');
    });

    test('Backspace and AC', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(rangeFieldsProvider.notifier);
      notifier.reset(['12', '34', '', '']);
      notifier.handleAction(BackspaceAction());
      expect(c.read(rangeFieldsProvider).fields[0], '1');
      notifier.handleAction(ClearAction());
      expect(c.read(rangeFieldsProvider).fields[0], '');
      expect(c.read(rangeFieldsProvider).fields[1], '34');
    });

    test('fields can be activated individually', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(rangeFieldsProvider.notifier);
      notifier.reset(['', '', '', '']);
      notifier.setActive(2);
      notifier.handleAction(const InsertCharAction('7'));
      expect(c.read(rangeFieldsProvider).fields[2], '7');
      expect(c.read(rangeFieldsProvider).active, 2);
      notifier.setActive(9);
      expect(c.read(rangeFieldsProvider).active, 2);
    });

    test('structure and special keys are ignored', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(rangeFieldsProvider.notifier);
      notifier.reset(['1', '', '', '']);
      for (final action in [
        FractionAction(),
        PowerAction(),
        const InsertCharAction('÷'),
        const InsertCharAction('×'),
        const InsertCharAction('+'),
        const InsertCharAction('x'),
        CommitAction(),
        UndoAction(),
      ]) {
        notifier.handleAction(action);
      }
      expect(c.read(rangeFieldsProvider).fields[0], '1');
    });

    test('haptics: light for a change, warning for a rejected key', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      final played = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('haptic_feedback'), (
            call,
          ) async {
            if (call.method == 'canVibrate') return true;
            played.add(call.method);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('haptic_feedback'),
              null,
            ),
      );
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(rangeFieldsProvider.notifier);
      notifier.reset(['', '', '', '']);
      notifier.handleAction(const InsertCharAction('1'));
      notifier.handleAction(const InsertCharAction('.'));
      notifier.handleAction(const InsertCharAction('.'));
      notifier.handleAction(const InsertCharAction('+'));
      return Future<void>.delayed(Duration.zero, () {
        expect(played, ['light', 'light', 'warning', 'warning']);
      });
    });
  });
}
