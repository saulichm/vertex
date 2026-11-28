import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/keypad/speech.dart';
import 'package:vertex/l10n/src/app_localizations_en.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex_math/vertex_math.dart';

KeySpec specOf(String id, KeyAction? action) =>
    KeySpec(id: id, label: KeyLabel.text(id), action: action);

void main() {
  final en = AppLocalizationsEn();

  group('keySpeechLabel', () {
    test('± and ENG are read as a function', () {
      expect(
        keySpeechLabel(en, specOf('sign', const ToggleSignAction())),
        'change sign',
      );
      expect(
        keySpeechLabel(
          en,
          specOf('engineering', const ToggleEngineeringFormAction()),
        ),
        'toggle engineering notation',
      );
    });
    test('concept examples (sine, fraction, square, root, equals)', () {
      String label(String id, KeyAction action) =>
          keySpeechLabel(en, specOf(id, action));
      expect(label('sin', const FuncAction(BuiltinRef('sin'))), 'sine');
      expect(label('frac', const FractionAction()), 'fraction');
      expect(label('square', const SquareAction()), 'square');
      expect(label('root', const RootAction()), 'square root');
      expect(label('equals', const CommitAction()), 'equals');
    });

    test('every function builtin resolves (registry coverage)', () {
      for (final builtin in Builtins.all) {
        if (builtin.kind != BuiltinKind.function) continue;
        final label = keySpeechLabel(
          en,
          specOf(builtin.id, FuncAction(builtin.ref)),
        );
        expect(label, builtin.speech, reason: builtin.id);
      }
    });

    test('actions without a label fall back to raw text', () {
      String label(String id, KeyAction? action, String text) => keySpeechLabel(
        en,
        KeySpec(id: id, label: KeyLabel.text(text), action: action),
      );
      expect(label('d5', const InsertCharAction('5'), '5'), '5');
      expect(label('plus', const InsertCharAction('+'), '+'), '+');
      expect(label('x', const InsertCharAction('x'), 'x'), 'x');
      expect(label('var0', const InsertCharAction('a'), 'a'), 'a');
    });

    test('special keys without an action', () {
      String byId(String id) => keySpeechLabel(en, specOf(id, null));
      expect(byId('sto'), 'store');
      expect(byId('rcl'), 'recall');
      expect(byId('shift'), 'shift');
      expect(byId('const'), 'Constants');
      expect(byId('mathconst'), 'Mathematical constants');
      // Spoken like the visible tab label "Basic".
      expect(byId('tab:std'), 'basic');
      expect(byId('tab:sys'), 'number systems');
      expect(byId('tab:more'), 'more');
      expect(byId('letter:close'), 'close');
      // `✓` is "done", with or without a commit action.
      for (final action in [null, const CommitAction()]) {
        expect(
          keySpeechLabel(
            en,
            KeySpec(
              id: 'equals',
              label: const KeyLabel.text('✓'),
              action: action,
            ),
          ),
          'done',
        );
      }
    });

    test('close all parentheses has an understandable spoken label', () {
      expect(
        keySpeechLabel(
          en,
          specOf('closeall', const CloseParenAction(all: true)),
        ),
        'close all enclosing parentheses',
      );
    });

    test('symbols and user functions', () {
      String label(KeyAction action) => keySpeechLabel(en, specOf('k', action));
      expect(
        label(const InsertSymbolAction(SymbolKind.factorial)),
        'factorial',
      );
      expect(label(const InsertSymbolAction(SymbolKind.percent)), 'percent');
      expect(label(const CubeAction()), 'cubed');
      expect(label(const ToggleResultFormAction()), 'fraction or decimal');
      expect(label(const DefineFunctionAction('f')), 'redefine f');
      expect(label(const FuncAction(BuiltinRef('div'))), 'integer division');
      expect(label(const FunctionKeyAction('f')), 'f');
    });
  });
}
