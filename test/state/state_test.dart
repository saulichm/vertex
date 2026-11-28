import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/state/definitions.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  ProviderContainer container() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  group('SettingsNotifier (M5)', () {
    test('all setters + reset', () {
      final c = container();
      final settings = c.read(settingsProvider.notifier)
        ..setTheme(ThemePreference.dark)
        ..setFormatMode(NumberFormatMode.fix)
        ..setFormatDigits(2)
        ..setSeparator(DecimalSeparatorPref.point)
        ..setDigitGrouping(false)
        ..setPreferFractions(true)
        ..setDisplayBase(16)
        ..setAngleStart(AngleStartPref.rad)
        ..setHaptics(false);
      final state = c.read(settingsProvider);
      expect(state.theme, ThemePreference.dark);
      expect(state.formatMode, NumberFormatMode.fix);
      expect(state.formatDigits, 2);
      expect(state.separator, DecimalSeparatorPref.point);
      expect(state.digitGrouping, isFalse);
      expect(state.preferFractions, isTrue);
      expect(state.displayBase, 16);
      expect(state.angleStart, AngleStartPref.rad);
      expect(state.haptics, isFalse);
      settings.reset();
      expect(c.read(settingsProvider), const Settings());
    });

    test('the number of digits is clamped', () {
      final c = container();
      final settings = c.read(settingsProvider.notifier)
        ..setFormatDigits(99)
        ..setFormatDigits(-3);
      expect(settings, isNotNull);
      expect(c.read(settingsProvider).formatDigits, 0);
    });

    test('base only 2/8/10/16, otherwise ignored', () {
      final c = container();
      expect(c.read(settingsProvider).displayBase, 10);
      final settings = c.read(settingsProvider.notifier)..setDisplayBase(3);
      expect(settings, isNotNull);
      expect(c.read(settingsProvider).displayBase, 10);
      c.read(settingsProvider.notifier).setDisplayBase(2);
      expect(c.read(settingsProvider).displayBase, 2);
    });
  });

  group('WorkspaceNotifier (M5)', () {
    test('toggle visibility', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..defineFunction('f', MathRow(const [CharNode('x')]));
      expect(c.read(workspaceProvider).functions['f']!.visible, isTrue);
      workspace.toggleVisible('f');
      expect(c.read(workspaceProvider).functions['f']!.visible, isFalse);
      // Unknown names and variables: no effect.
      workspace.toggleVisible('g');
      workspace
        ..defineVariable(
          'a',
          MathRow(const [CharNode('1')]),
          RationalValue.fromInt(1),
        )
        ..toggleVisible('a');
      expect(c.read(workspaceProvider).revision, 3);
    });

    test('restoring an overwritten function must not close a cycle', () {
      MathRow call(String name) => MathRow([
        FuncNode(
          function: UserFunctionRef(name),
          args: const [
            MathRow([CharNode('x')]),
          ],
        ),
      ]);
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..defineFunction('g', call('f'));
      // g is overwritten by a variable, then f is defined in terms of g.
      final previous = workspace.defineVariable(
        'g',
        MathRow(const [CharNode('5')]),
        RationalValue.fromInt(5),
      );
      workspace.defineFunction('f', call('g'));
      final before = c.read(workspaceProvider);
      expect(
        workspace.restoreDefinition('g', function: previous.function),
        isFalse,
      );
      expect(c.read(workspaceProvider), before);
      // Without the conflicting definition the restore works.
      workspace.deleteName('f');
      expect(
        workspace.restoreDefinition('g', function: previous.function),
        isTrue,
      );
      expect(c.read(workspaceProvider).functions.keys, ['g']);
      expect(c.read(workspaceProvider).variables, isEmpty);
    });

    test('clear', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..defineFunction('f', MathRow(const [CharNode('x')]));
      expect(c.read(workspaceProvider).functions, isNotEmpty);
      workspace.clear();
      final cleared = c.read(workspaceProvider);
      expect(cleared.variables, isEmpty);
      expect(cleared.functions, isEmpty);
    });
  });

  group('WorkspaceNotifier.define: the one way to write a definition', () {
    MathRow row(String chars) =>
        MathRow([for (final c in chars.split('')) CharNode(c)]);
    MathRow call(String name) => MathRow([
      FuncNode(
        function: UserFunctionRef(name),
        args: const [
          MathRow([CharNode('x')]),
        ],
      ),
    ]);

    test('a variable is written and reports what it replaced', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier);
      final first = workspace.define(
        NewVariable(
          name: 'a',
          source: row('5'),
          value: RationalValue.fromInt(5),
        ),
      );
      expect(first, isA<Defined>());
      expect((first as Defined).name, 'a');
      expect(first.replaced, isFalse);
      final second = workspace.define(
        NewVariable(
          name: 'a',
          source: row('7'),
          value: RationalValue.fromInt(7),
        ),
      ) as Defined;
      expect(second.replaced, isTrue);
      expect(second.replacedVariable!.value, RationalValue.fromInt(5));
      expect(second.replacedFunction, isNull);
      expect(
        c.read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(7),
      );
    });

    test('a named function replaces a variable of that name', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..define(
          NewVariable(
            name: 'f',
            source: row('5'),
            value: RationalValue.fromInt(5),
          ),
        );
      final result =
          workspace.define(NewFunction(name: 'f', body: row('x'))) as Defined;
      expect(result.replacedVariable, isNotNull);
      expect(c.read(workspaceProvider).variables, isEmpty);
      expect(c.read(workspaceProvider).functions.keys, ['f']);
    });

    test('a function without a name gets the next free one', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..define(NewFunction(name: 'f', body: row('x')))
        ..define(
          NewVariable(
            name: 'g',
            source: row('5'),
            value: RationalValue.fromInt(5),
          ),
        );
      final result = workspace.define(NewFunction(body: row('2x')));
      expect((result as Defined).name, 'h');
      expect(result.replaced, isFalse);
      expect(c.read(workspaceProvider).functions['h']!.body, row('2x'));
    });

    test('with all names in use a function without a name is not '
        'written', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier);
      for (final name in funcProposalOrder) {
        workspace.define(
          name == 'f'
              ? NewFunction(name: name, body: row('x'))
              : NewVariable(
                  name: name,
                  source: row('5'),
                  value: RationalValue.fromInt(5),
                ),
        );
      }
      final before = c.read(workspaceProvider);
      expect(workspace.define(NewFunction(body: row('2x'))), isA<NoFreeName>());
      expect(c.read(workspaceProvider), same(before));
    });

    test('a function that calls itself is rejected', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier);
      final result = workspace.define(NewFunction(name: 'f', body: call('f')));
      expect(result, isA<DefinitionRejected>());
      expect((result as DefinitionRejected).error, isA<CircularDefinition>());
      expect(c.read(workspaceProvider).functions, isEmpty);
    });

    test('a function that closes a cycle through another one is '
        'rejected, the old definition stays', () {
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..define(NewFunction(name: 'f', body: row('x')))
        ..define(NewFunction(name: 'g', body: call('f')));
      final before = c.read(workspaceProvider);
      final result = workspace.define(NewFunction(name: 'f', body: call('g')));
      expect(result, isA<DefinitionRejected>());
      expect(c.read(workspaceProvider), same(before));
      expect(c.read(workspaceProvider).functions['f']!.body, row('x'));
    });

    test('a function without a name cannot close a cycle either', () {
      // The next free name is `g`; the body calls `g`.
      final c = container();
      final workspace = c.read(workspaceProvider.notifier)
        ..define(NewFunction(name: 'f', body: row('x')));
      final result = workspace.define(NewFunction(body: call('g')));
      expect(result, isA<DefinitionRejected>());
      expect(c.read(workspaceProvider).functions.keys, ['f']);
    });
  });

  group('HistoryNotifier (M5)', () {
    HistoryEntry add(ProviderContainer c, {DateTime? now}) => c
        .read(historyProvider.notifier)
        .addEntry(
          kind: HistoryKind.calculation,
          input: MathRow(const [CharNode('1')]),
          result: RationalValue.fromInt(1),
          angleMode: AngleMode.deg,
          now: now,
        );

    test('clear returns the entries for undo, ans stays', () {
      final c = container();
      add(c);
      c.read(historyProvider.notifier).setAns(RationalValue.fromInt(9));
      final removed = c.read(historyProvider.notifier).clear();
      expect(removed, hasLength(1));
      expect(c.read(historyProvider).entries, isEmpty);
      expect(c.read(historyProvider).ans, RationalValue.fromInt(9));
    });

    test('restore keeps new entries', () {
      final c = container();
      final first = add(c, now: DateTime.utc(2026, 1, 1));
      final removed = c.read(historyProvider.notifier).clear();
      final second = add(c, now: DateTime.utc(2026, 1, 2));
      c.read(historyProvider.notifier).restoreEntries(removed);
      final entries = c.read(historyProvider).entries;
      expect([for (final e in entries) e.id], [first.id, second.id]);
    });

    test('restore truncates to maxEntries (the newest stay)', () {
      final c = container();
      for (var i = 0; i < HistoryNotifier.maxEntries; i++) {
        add(c);
      }
      final removed = c.read(historyProvider.notifier).clear();
      final last = add(c);
      c.read(historyProvider.notifier).restoreEntries(removed);
      final entries = c.read(historyProvider).entries;
      expect(entries, hasLength(HistoryNotifier.maxEntries));
      expect(entries.last.id, last.id);
      expect(entries.first.id, removed[1].id);
    });

    test('reset clears history and ans', () {
      final c = container();
      add(c);
      c.read(historyProvider.notifier)
        ..setAns(RationalValue.fromInt(9))
        ..reset();
      expect(c.read(historyProvider), HistoryState());
    });
  });
}
