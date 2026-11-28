import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/state/active_editors.dart';
import 'package:vertex/state/editor_events.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Controllable clock.
final class FakeClock {
  FakeClock(this.now);

  DateTime now;

  DateTime call() => now;
}

final class Harness {
  Harness() : clock = FakeClock(DateTime(2026, 1, 1)) {
    container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(clock.call)],
    );
  }

  final FakeClock clock;
  late final ProviderContainer container;

  EditorNotifier get editor =>
      container.read(calculatorEditorProvider.notifier);

  EditorState get state => container.read(calculatorEditorProvider);

  /// Types [chars] character by character.
  void type(String chars) {
    for (final c in chars.runes.map(String.fromCharCode)) {
      editor.handleAction(InsertCharAction(c));
    }
  }

  /// Row text via linearization.
  String text() => switch (toLinear(state.root)) {
    Ok(:final value) => value,
    Err(:final error) => throw StateError('toLinear: $error'),
  };

  void dispose() => container.dispose();
}

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  group('active editors', () {
    test('without a claim the calculator is active', () {
      expect(ActiveEditors().target, EditorTarget.calculator);
    });

    test('the editor opened last is active, closing returns to the one '
        'before', () {
      final editors = ActiveEditors();
      final graph = editors.claim(EditorTarget.graph);
      expect(editors.target, EditorTarget.graph);
      final detail = editors.claim(EditorTarget.detail);
      expect(editors.target, EditorTarget.detail);
      editors.release(detail);
      expect(editors.target, EditorTarget.graph);
      editors.release(graph);
      expect(editors.target, EditorTarget.calculator);
    });

    test('closing out of order keeps the editor on top active', () {
      final editors = ActiveEditors();
      final graph = editors.claim(EditorTarget.graph);
      final range = editors.claim(EditorTarget.range);
      editors.release(graph);
      expect(editors.target, EditorTarget.range);
      editors.release(range);
      // Releasing twice has no effect.
      editors.release(range);
      expect(editors.target, EditorTarget.calculator);
    });

    test('an editor that cannot be reached is skipped', () {
      final editors = ActiveEditors();
      var graphReachable = true;
      editors.claim(EditorTarget.graph).isReachable = () => graphReachable;
      var detailReachable = false;
      editors.claim(EditorTarget.detail).isReachable = () => detailReachable;
      expect(editors.target, EditorTarget.graph);
      detailReachable = true;
      expect(editors.target, EditorTarget.detail);
      detailReachable = false;
      graphReachable = false;
      expect(editors.target, EditorTarget.calculator);
    });
  });

  group('dispatch', () {
    test('types digits and operators', () {
      h.type('1+2');
      expect(h.text(), '1+2');
      expect(h.state.cursor, Cursor(EditorPath(), 3));
    });

    test('insertPower creates an exponent, cursor inside', () {
      h.type('2');
      h.editor.handleAction(const PowerAction());
      final root = h.state.root;
      expect(root.nodes[1], isA<SupNode>());
      expect(h.state.cursor.row.steps, const [PathStep(1, 0)]);
    });

    test('SquareAction creates ², cursor outside', () {
      h.type('3');
      h.editor.handleAction(const SquareAction());
      expect(h.text(), '3^2');
      expect(h.state.cursor, Cursor(EditorPath(), 2));
    });

    test('InverseAction creates ⁻¹, cursor outside', () {
      h.type('3');
      h.editor.handleAction(const InverseAction());
      expect(h.text(), '3^-1');
      expect(h.state.cursor, Cursor(EditorPath(), 2));
    });

    test('ExpEAction builds e^□', () {
      h.editor.handleAction(const ExpEAction());
      final root = h.state.root;
      expect(root.nodes[0], isA<SymbolNode>());
      expect(root.nodes[1], isA<SupNode>());
      expect(h.state.cursor.row.steps, const [PathStep(1, 0)]);
    });

    test('Exp10Action builds 10^□', () {
      h.editor.handleAction(const Exp10Action());
      final root = h.state.root;
      expect(root.nodes[0], isA<CharNode>());
      expect(root.nodes[1], isA<CharNode>());
      expect(root.nodes[2], isA<SupNode>());
    });

    test('NthRootAction creates a root with index', () {
      h.editor.handleAction(const NthRootAction());
      expect(h.state.root.nodes[0], isA<RootNode>());
      expect((h.state.root.nodes[0] as RootNode).index, isNotNull);
    });
  });

  group('decimal separator', () {
    test('separator without a digit → 0.', () {
      h.editor.handleAction(const InsertCharAction(','));
      expect(h.text(), '0.');
    });

    test('separator after an operator → 0.', () {
      h.type('1+');
      h.editor.handleAction(const InsertCharAction(','));
      expect(h.text(), '1+0.');
    });

    test('second separator without a stray 0', () {
      h.editor.handleAction(const InsertCharAction(','));
      h.editor.handleAction(const InsertCharAction(','));
      expect(h.text(), '0.');
    });

    test('separator in an empty fraction numerator → 0.', () {
      h.editor.handleAction(const FractionAction());
      h.editor.handleAction(const InsertCharAction('.'));
      expect(h.text(), '0./()');
    });
  });

  group('chain rule', () {
    void commitSum() {
      h.type('1+2');
      h.editor.handleAction(const CommitAction());
    }

    test('+ after a commit → ans+', () {
      commitSum();
      h.editor.handleAction(const InsertCharAction('+'));
      expect(h.text(), 'ans+');
      h.type('1');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.value, RationalValue.fromInt(4));
    });

    test('× ÷ % ! □ⁿ x² x⁻¹ prepend ans', () {
      for (final action in [
        const InsertCharAction('×'),
        const InsertCharAction('÷'),
        const InsertSymbolAction(SymbolKind.percent),
        const InsertSymbolAction(SymbolKind.factorial),
        const PowerAction(),
        const SquareAction(),
        const InverseAction(),
      ]) {
        commitSum();
        h.editor.handleAction(action);
        expect(
          h.state.root.nodes[0],
          isA<SymbolNode>().having((n) => n.kind, 'kind', SymbolKind.ans),
          reason: '$action',
        );
      }
    });

    test('a fraction after a commit does not prepend ans', () {
      commitSum();
      h.editor.handleAction(const FractionAction());
      expect(h.state.root.nodes[0], isA<FractionNode>());
    });

    test('− outside the window → a fresh negative number', () {
      commitSum();
      h.clock.now = h.clock.now.add(const Duration(seconds: 2));
      h.editor.handleAction(const InsertCharAction('−'));
      expect(h.text(), '-');
    });

    test('− within the 1.5 s window → ans−', () {
      commitSum();
      h.clock.now = h.clock.now.add(const Duration(seconds: 1));
      h.editor.handleAction(const InsertCharAction('−'));
      expect(h.text(), 'ans-');
    });

    test('the chain is one undo step', () {
      commitSum();
      h.editor.handleAction(const InsertCharAction('+'));
      h.editor.undo();
      expect(h.state.root.nodes, isEmpty);
    });
  });

  group('two-argument function keys', () {
    test('10 nCr 3 becomes nCr(10, 3) and commits 120', () {
      h.type('10');
      h.editor.handleAction(const FuncAction(BuiltinRef('nCr')));
      h.type('3');
      expect(h.text(), 'nCr(10, 3)');
      final out = h.editor.commit();
      expect(out.value, RationalValue.fromInt(120));
    });

    test('one undo step restores the operand', () {
      h.type('10');
      h.editor.handleAction(const FuncAction(BuiltinRef('mod')));
      h.editor.undo();
      expect(h.text(), '10');
    });
  });

  group('HEX input from the hardware keyboard', () {
    void letters(String text) {
      for (final c in text.split('')) {
        h.editor.handleAction(TypeLetterAction(c));
      }
    }

    setUp(() => h.editor.handleAction(const DisplayBaseAction(16)));

    test('a–f are hex digits, not variables', () {
      letters('ff');
      expect(h.text(), '0xff');
      h.type('1');
      expect(h.text(), '0xff1');
    });

    test('a typed prefix is not doubled', () {
      h.type('0');
      letters('xff');
      expect(h.text(), '0xff');
    });

    test('the separator is rejected in a base literal', () {
      letters('ff');
      h.type('.');
      expect(h.text(), '0xff');
      h.editor.handleAction(const DisplayBaseAction(10));
      h.type('.');
      expect(h.text(), '0xff');
    });

    test('other letters stay variables', () {
      letters('x');
      expect(h.text(), 'x');
    });
  });

  group('chain rule after a commit without a result', () {
    test('an operator after a definition does not prepend ans', () {
      h.editor.handleAction(const FunctionKeyAction('f'));
      h.type('x');
      expect(h.editor.commit().ok, isTrue);
      h.type('+');
      expect(h.text(), '+');
    });

    test('an operator after a calculation still does', () {
      h.type('1+2');
      expect(h.editor.commit().ok, isTrue);
      h.type('+');
      expect(h.text(), 'ans+');
    });
  });

  group('store as', () {
    test('a failed STO keeps the typed input', () {
      h.type('1÷0');
      h.editor.handleAction(const StoreAsAction('a'));
      expect(h.text(), '1/0');
      expect(h.container.read(commitErrorProvider), isNotNull);
      h.editor.undo();
      expect(h.text(), '1/');
    });

    test('undo after a successful STO restores the typed input', () {
      h.type('2+3');
      h.editor.handleAction(const StoreAsAction('a'));
      expect(h.text(), isEmpty);
      h.editor.undo();
      expect(h.text(), '2+3');
    });
  });

  group('undo/redo', () {
    test('undo/redo restore characters', () {
      h.type('12');
      h.editor.undo();
      expect(h.text(), '1');
      h.editor.undo();
      expect(h.state.root.nodes, isEmpty);
      h.editor.redo();
      expect(h.text(), '1');
    });

    test('a new action discards redo', () {
      h.type('12');
      h.editor.undo();
      h.type('3');
      h.editor.redo();
      expect(h.text(), '13');
    });

    test('cursor moves are not undo steps', () {
      h.type('12');
      h.editor.handleAction(const MoveLeftAction());
      h.editor.handleAction(SetCursorAction(Cursor(EditorPath(), 0)));
      h.editor.handleAction(const MoveRightAction());
      h.editor.undo();
      expect(h.text(), '1');
    });

    test('cursor moves keep redo', () {
      h.type('12');
      h.editor.undo();
      h.editor.handleAction(const MoveLeftAction());
      h.editor.redo();
      expect(h.text(), '12');
    });

    test('undo depth is limited to 50', () {
      h.type(''.padLeft(55, '1'));
      for (var i = 0; i < 50; i++) {
        h.editor.undo();
      }
      expect(h.text(), '11111');
      h.editor.undo();
      expect(h.text(), '11111');
    });

    test('ClearAction clears, undo restores', () {
      h.type('1+2');
      h.editor.handleAction(const ClearAction());
      expect(h.state.root.nodes, isEmpty);
      h.editor.undo();
      expect(h.text(), '1+2');
    });
  });

  group('function key and store', () {
    test('a new function starts the definition f(x) ≔', () {
      h.editor.handleAction(const FunctionKeyAction('f'));
      expect(h.text(), 'f(x) := ');
      expect(h.state.cursor, Cursor(EditorPath(), 2));
    });

    test('a defined function inserts a call', () {
      h.editor.handleAction(const FunctionKeyAction('f'));
      h.type('x+1');
      h.editor.handleAction(const CommitAction());
      h.editor.handleAction(const FunctionKeyAction('f'));
      final root = h.state.root;
      expect(root.nodes[0], isA<FuncNode>());
      expect((root.nodes[0] as FuncNode).function, const UserFunctionRef('f'));
      expect((root.nodes[0] as FuncNode).args.single.nodes, isEmpty);
    });

    test('StoreAs defines a variable and commits', () {
      h.type('3×4');
      h.editor.handleAction(const StoreAsAction('a'));
      final workspace = h.container.read(workspaceProvider);
      expect(workspace.variables['a']!.value, RationalValue.fromInt(12));
      expect(h.state.root.nodes, isEmpty);
      final history = h.container.read(historyProvider);
      expect(history.entries.single.kind, HistoryKind.variableDefinition);
    });

    test('StoreAs with an empty input has no effect', () {
      h.editor.handleAction(const StoreAsAction('a'));
      expect(h.container.read(workspaceProvider).variables, isEmpty);
    });
  });

  group('commit', () {
    test('an empty input has no effect', () {
      final outcome = h.editor.commit();
      expect(outcome.empty, isTrue);
      expect(h.container.read(historyProvider).entries, isEmpty);
    });

    test('a calculation commits, sets ans, clears the input', () {
      h.type('1+2');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.value, RationalValue.fromInt(3));
      expect(h.state.root.nodes, isEmpty);
      expect(h.container.read(historyProvider).ans, RationalValue.fromInt(3));
      final fx = h.container.read(lastCommitProvider)!;
      expect(fx.kind, HistoryKind.calculation);
      expect(fx.value, RationalValue.fromInt(3));
      expect(fx.entryId, outcome.entry!.id);
    });

    test('an error sets message, shake, cursor; the input stays', () {
      h.type('1+');
      final shakes = h.container.read(commitShakeProvider);
      final outcome = h.editor.commit();
      expect(outcome.ok, isFalse);
      expect(outcome.error, isNotNull);
      expect(h.container.read(commitErrorProvider), outcome.error);
      expect(h.container.read(commitShakeProvider), shakes + 1);
      expect(h.text(), '1+');
      expect(h.container.read(historyProvider).entries, isEmpty);
    });

    test('input clears the error message, navigation does not', () {
      h.type('1+');
      h.editor.handleAction(const CommitAction());
      expect(h.container.read(commitErrorProvider), isNotNull);
      h.editor.handleAction(const MoveLeftAction());
      expect(h.container.read(commitErrorProvider), isNotNull);
      h.editor.handleAction(const InsertCharAction('2'));
      expect(h.container.read(commitErrorProvider), isNull);
    });

    test('an x expression becomes a function entry, ans stays', () {
      h.type('x+1');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.entry!.kind, HistoryKind.function);
      expect(outcome.value, isNull);
      expect(h.container.read(historyProvider).ans, RationalValue.fromInt(0));
    });

    test('define a variable', () {
      h.type('a');
      h.editor.handleAction(const InsertSymbolAction(SymbolKind.assign));
      h.type('3×4');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.value, RationalValue.fromInt(12));
      expect(outcome.entry!.kind, HistoryKind.variableDefinition);
      expect(outcome.entry!.definedName, 'a');
      expect(
        h.container.read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(12),
      );
    });

    test('an overwrite reports the displaced definition', () {
      void defineA(String body) {
        h.type('a');
        h.editor.handleAction(const InsertSymbolAction(SymbolKind.assign));
        h.type(body);
      }

      defineA('1');
      h.editor.handleAction(const CommitAction());
      defineA('2');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.override, isNotNull);
      expect(outcome.override!.name, 'a');
      expect(outcome.override!.variable!.value, RationalValue.fromInt(1));
      expect(h.container.read(overrideEventProvider), same(outcome.override));
      expect(
        h.container.read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(2),
      );
      expect(h.container.read(overrideEventProvider), same(outcome.override));
    });

    test('a reserved name is rejected', () {
      h.editor.handleAction(const InsertSymbolAction(SymbolKind.pi));
      h.editor.handleAction(const InsertSymbolAction(SymbolKind.assign));
      h.type('3');
      final outcome = h.editor.commit();
      expect(outcome.ok, isFalse);
      expect(h.container.read(workspaceProvider).variables, isEmpty);
    });

    test('define a function', () {
      h.editor.handleAction(const FunctionKeyAction('f'));
      h.type('x+1');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.value, isNull);
      expect(outcome.entry!.kind, HistoryKind.functionDefinition);
      expect(h.container.read(workspaceProvider).functions, contains('f'));
    });

    test('a cyclic definition is rejected', () {
      // Build a call node for a defined function + argument x.
      void callX(String name) {
        h.editor.handleAction(FunctionKeyAction(name));
        h.type('x');
        h.editor.handleAction(const MoveRightAction());
      }

      // g(x) ≔ x+1 (leaf).
      h.editor.handleAction(const FunctionKeyAction('g'));
      h.type('x+1');
      h.editor.handleAction(const CommitAction());
      // f(x) ≔ g(x).
      h.editor.handleAction(const FunctionKeyAction('f'));
      callX('g');
      final fOutcome = h.editor.commit();
      expect(fOutcome.ok, isTrue);
      // Rebuild g(x) ≔ f(x) (back edge → cycle).
      callX('g');
      h.editor.handleAction(const InsertSymbolAction(SymbolKind.assign));
      callX('f');
      final outcome = h.editor.commit();
      expect(outcome.ok, isFalse);
      expect(h.container.read(workspaceProvider).functions, hasLength(2));
      expect(h.container.read(historyProvider).entries, hasLength(2));
    });

    test('a cycle-free redefinition reports an override', () {
      h.editor.handleAction(const FunctionKeyAction('g'));
      h.type('x+1');
      h.editor.handleAction(const CommitAction());
      // Rebuild g(x) ≔ x+2.
      h.editor.handleAction(const FunctionKeyAction('g'));
      h.type('x');
      h.editor.handleAction(const MoveRightAction());
      h.editor.handleAction(const InsertSymbolAction(SymbolKind.assign));
      h.type('x+2');
      final outcome = h.editor.commit();
      expect(outcome.ok, isTrue);
      expect(outcome.override, isNotNull);
      expect(outcome.override!.function, isNotNull);
      expect(h.container.read(overrideEventProvider), same(outcome.override));
    });

    test('the first exponent gives the tip exactly once', () {
      h.type('2');
      h.editor.handleAction(const PowerAction());
      h.type('3');
      h.editor.handleAction(const MoveRightAction());
      final first = h.editor.commit();
      expect(first.ok, isTrue);
      expect(first.tip, TipIds.supExit);
      expect(h.container.read(tipEventProvider), TipIds.supExit);

      h.type('2');
      h.editor.handleAction(const PowerAction());
      h.type('3');
      h.editor.handleAction(const MoveRightAction());
      final second = h.editor.commit();
      expect(second.ok, isTrue);
      expect(second.tip, isNull);
    });

    test(
      'a calculation raises an announcement event, a definition does not',
      () {
        h.type('1+2');
        final calc = h.editor.commit();
        expect(calc.ok, isTrue);
        expect(h.container.read(announceEventProvider), same(calc.value));
        h.container.read(announceEventProvider.notifier).clear();
        h.type('a');
        h.editor.handleAction(const InsertSymbolAction(SymbolKind.assign));
        h.type('5');
        final def = h.editor.commit();
        expect(def.ok, isTrue);
        expect(h.container.read(announceEventProvider), isNull);
      },
    );

    test('replaceInput sets the row and the cursor to the end', () {
      final row = switch (fromLinear('1+2')) {
        Ok(:final value) => value,
        Err(:final error) => throw StateError('fromLinear: $error'),
      };
      h.editor.replaceInput(row);
      expect(h.text(), '1+2');
      expect(h.state.cursor, Cursor(EditorPath(), 3));
    });
  });

  group('base and chip actions', () {
    test('DisplayBase sets the display base, without an undo step', () {
      h.type('1');
      h.editor.handleAction(const DisplayBaseAction(16));
      expect(h.container.read(settingsProvider).displayBase, 16);
      h.editor.handleAction(const UndoAction());
      expect(h.text(), isEmpty);
      expect(h.container.read(settingsProvider).displayBase, 16);
    });

    test('InsertText inserts in one undo step', () {
      h.editor.handleAction(const InsertTextAction('0b'));
      expect(h.text(), '0b');
      h.editor.handleAction(const UndoAction());
      expect(h.text(), isEmpty);
    });

    test('InsertChip computes with the constant value', () {
      final c = PhysicalConstants.byId('c')!;
      h.editor.handleAction(InsertChipAction(c.value));
      final result = h.editor.commit();
      expect(result.ok, isTrue);
      expect(h.container.read(historyProvider).entries.last.result, c.value);
    });
  });
}
