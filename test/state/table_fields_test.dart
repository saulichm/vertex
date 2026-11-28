import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/numeric_fields.dart';

void main() {
  ProviderContainer container() => ProviderContainer.test();

  group('TableFieldsNotifier', () {
    test('digits and separator end up in the active field', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(tableFieldsProvider.notifier);
      notifier.reset(['', '']);
      notifier.handleAction(const InsertCharAction('1'));
      notifier.handleAction(const InsertCharAction('2'));
      notifier.handleAction(const InsertCharAction(','));
      notifier.handleAction(const InsertCharAction('5'));
      expect(c.read(tableFieldsProvider).fields[0], '12.5');
      // A second separator is ignored.
      notifier.handleAction(const InsertCharAction('.'));
      expect(c.read(tableFieldsProvider).fields[0], '12.5');
    });

    test('minus toggles the sign', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(tableFieldsProvider.notifier);
      notifier.reset(['3', '']);
      notifier.handleAction(const InsertCharAction('−'));
      expect(c.read(tableFieldsProvider).fields[0], '-3');
      notifier.handleAction(const InsertCharAction('−'));
      expect(c.read(tableFieldsProvider).fields[0], '3');
    });

    test('Backspace and AC', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(tableFieldsProvider.notifier);
      notifier.reset(['12', '34']);
      notifier.handleAction(BackspaceAction());
      expect(c.read(tableFieldsProvider).fields[0], '1');
      notifier.handleAction(ClearAction());
      expect(c.read(tableFieldsProvider).fields[0], '');
      expect(c.read(tableFieldsProvider).fields[1], '34');
    });

    test('fields can be activated individually', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(tableFieldsProvider.notifier);
      notifier.reset(['', '']);
      notifier.setActive(1);
      notifier.handleAction(const InsertCharAction('7'));
      expect(c.read(tableFieldsProvider).fields[1], '7');
      expect(c.read(tableFieldsProvider).active, 1);
      notifier.setActive(9);
      expect(c.read(tableFieldsProvider).active, 1);
    });

    test('structure and special keys are ignored', () {
      final c = container();
      addTearDown(c.dispose);
      final notifier = c.read(tableFieldsProvider.notifier);
      notifier.reset(['1', '']);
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
      expect(c.read(tableFieldsProvider).fields[0], '1');
    });
  });
}
