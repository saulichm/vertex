import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/state/definitions.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  List<String> ids(List<List<KeySpec>> rows) => [
    for (final row in rows)
      for (final spec in row) spec.id,
  ];

  group('template labels', () {
    /// Label in the editor test notation, where an empty slot is `□`.
    String shown(MathRow row) => debugString(
      EditorState(root: row, cursor: Cursor(EditorPath(), row.length)),
    );

    test('name their operand x and a second parameter n', () {
      expect(shown(powerLabel), r'x^{n}|');
      expect(shown(rootLabel), r'\sqrt{x}|');
      expect(shown(nthRootLabel), r'\sqrt[n]{x}|');
      expect(shown(sciExpLabel), contains('n'));
      expect(shown(logBaseLabel), contains('x'));
      expect(shown(funcCallLabel('f')), contains('x'));
    });

    test('only the fraction templates show empty slots', () {
      final keys = [
        ...mainFieldSpec(separator: ',').expand((row) => row),
        ...stdPage.expand((row) => row),
        ...sysPage(radix: 10).expand((row) => row),
        ...morePage.expand((row) => row),
      ];
      final withSlots = <String>{};
      for (final key in keys) {
        for (final spec in [key, ?key.shifted]) {
          final label = spec.label;
          if (label is MathLabel && shown(label.row).contains('□')) {
            withSlots.add(spec.id);
          }
        }
      }
      expect(withSlots, {'frac', 'mixedfrac'});
    });
  });

  group('main field', () {
    test('is 4×5 like the school calculator block (concept 6.2)', () {
      final rows = mainFieldSpec(separator: ',');
      expect(rows.length, 4);
      for (final row in rows) {
        expect(row.length, 5);
      }
      // School calculator: 7 8 9 DEL AC / 4 5 6 × ÷ / 1 2 3 + − /
      // 0 , ×10ˣ Ans =.
      expect(ids(rows), [
        'd7',
        'd8',
        'd9',
        'backspace',
        'clear',
        'd4',
        'd5',
        'd6',
        'mul',
        'div',
        'd1',
        'd2',
        'd3',
        'plus',
        'minus',
        'd0',
        'separator',
        'sciexp',
        'ans',
        'equals',
      ]);
    });

    test('the separator key shows the active separator', () {
      KeySpec sep(String s) => mainFieldSpec(separator: s)[3][1];
      expect((sep(',').label as TextLabel).text, ',');
      expect(sep(',').action, const InsertCharAction(','));
      expect((sep('.').label as TextLabel).text, '.');
      expect(sep('.').action, const InsertCharAction('.'));
    });

    test('digits, ⌫, AC, Ans and = have actions', () {
      final rows = mainFieldSpec(separator: ',');
      expect(rows[0][0].action, const InsertCharAction('7'));
      expect(rows[3][0].action, const InsertCharAction('0'));
      expect(rows[0][3].action, const BackspaceAction());
      expect(rows[0][3].repeat, isTrue);
      expect(rows[0][4].action, const ClearAction());
      expect(rows[3][3].action, const InsertSymbolAction(SymbolKind.ans));
      expect(rows[3][4].action, const CommitAction());
    });

    test('operators are of kind op, = is commit', () {
      final rows = mainFieldSpec(separator: ',');
      for (final id in ['div', 'mul', 'minus', 'plus', 'sciexp', 'ans']) {
        final spec = rows.expand((r) => r).singleWhere((s) => s.id == id);
        expect(spec.kind, KeyKind.op, reason: id);
      }
      expect(rows[3][2].label, isA<MathLabel>());
      expect(rows[3][4].kind, KeyKind.commit);
      expect(rows[0][0].kind, KeyKind.digit);
      expect(rows[0][3].kind, KeyKind.digit);
      expect(rows[0][4].kind, KeyKind.digit);
      for (final spec in rows.expand((r) => r)) {
        expect(spec.shifted, isNull, reason: spec.id);
      }
    });

    test('numeric variant: Ans disabled, ✓ without an action', () {
      final rows = mainFieldSpec(
        separator: '.',
        xEnabled: false,
        confirmKey: true,
      );
      expect(rows[3][3].enabled, isFalse);
      final equals = rows[3][4];
      expect((equals.label as TextLabel).text, '✓');
      expect(equals.action, isNull);
      expect(equals.kind, KeyKind.commit);
    });
  });

  group('deck pages', () {
    test('Std is 3×6 in school calculator arrangement', () {
      expect(stdPage, hasLength(3));
      expect(ids(stdPage), [
        'frac',
        'root',
        'square',
        'power',
        'log',
        'ln',
        'x',
        'y',
        'inverse',
        'sin',
        'cos',
        'tan',
        'sto',
        'const',
        'lparen',
        'rparen',
        'sd',
        'pi',
      ]);
      for (final spec in withShifted(stdPage)) {
        expect(spec.kind, KeyKind.deck, reason: spec.id);
      }
      // SHIFT is in the toolbar, not in the deck.
      expect(ids(stdPage), isNot(contains(shiftKeyId)));
      // Special keys without an action (pickers).
      for (final id in ['sto', 'rcl', 'const', 'mathconst']) {
        final spec = withShifted(stdPage).singleWhere((s) => s.id == id);
        expect(spec.action, isNull, reason: id);
      }
    });

    test('Std: second functions via SHIFT', () {
      final shifted = {
        for (final spec in stdPage.expand((r) => r))
          if (spec.shifted != null) spec.id: spec.shifted!.id,
      };
      // Every Basic key has a related second function.
      expect(shifted, {
        'frac': 'mixedfrac',
        'root': 'nthroot',
        'square': 'cube',
        'power': 'exp10',
        'log': 'logbase',
        'ln': 'expe',
        'inverse': 'percent',
        'x': 'assign',
        'y': 'degree',
        'sin': 'asin',
        'cos': 'acos',
        'tan': 'atan',
        'sto': 'rcl',
        'const': 'mathconst',
        'lparen': 'abs',
        'rparen': 'sign',
        'pi': 'e',
        'sd': 'engineering',
      });
      KeySpec key(String id) =>
          withShifted(stdPage).singleWhere((s) => s.id == id);
      expect(key('sd').action, const ToggleResultFormAction());
      expect(key('cube').action, const CubeAction());
      expect(key('logbase').action, const FuncAction(BuiltinRef('log_base')));
      expect(key('mixedfrac').action, const MixedFractionAction());
      expect(key('engineering').action, const ToggleEngineeringFormAction());
      expect(key('sign').action, const ToggleSignAction());
    });

    test('Basic and More have a second function everywhere', () {
      for (final spec in [...stdPage, ...morePage].expand((row) => row)) {
        expect(spec.shifted, isNotNull, reason: spec.id);
        expect(spec.shifted!.id, isNot(spec.id));
      }
    });

    test('Std + main field cover all earlier functions', () {
      final all = {
        for (final s in withShifted(stdPage)) s.id,
        for (final s in mainFieldSpec(separator: ',').expand((r) => r)) s.id,
      };
      const previous =
          'lparen rparen x backspace clear div frac mul power minus root '
          'separator sciexp plus equals sin cos tan asin acos atan ln log '
          'expe exp10 pi e square inverse percent sto rcl const';
      for (final id in previous.split(' ')) {
        expect(all, contains(id), reason: id);
      }
    });

    test('Number systems is 2×6 without bit operations', () {
      expect(ids(sysPage(radix: 10)), [
        'hex',
        'dec',
        'oct',
        'bin',
        '',
        '',
        'ha',
        'hb',
        'hc',
        'hd',
        'he',
        'hf',
      ]);
      expect(
        withShifted(sysPage(radix: 16)).where((k) => k.shifted != null),
        isEmpty,
      );
    });

    test('Sys highlights the number system, A–F only in HEX', () {
      KeySpec key(int radix, String id) =>
          sysPage(radix: radix).expand((r) => r).singleWhere((s) => s.id == id);
      expect(key(16, 'hex').selected, isTrue);
      expect(key(16, 'dec').selected, isFalse);
      expect(key(2, 'bin').selected, isTrue);
      expect(key(16, 'ha').enabled, isTrue);
      expect(key(10, 'ha').enabled, isFalse);
      expect(key(8, 'hf').enabled, isFalse);
    });

    test('the main field disables digits outside the base', () {
      Map<String, bool> enabled(int radix) => {
        for (final spec in mainFieldSpec(
          separator: ',',
          radix: radix,
        ).expand((r) => r))
          spec.id: spec.enabled,
      };
      final bin = enabled(2);
      expect(bin['d0'], isTrue);
      expect(bin['d1'], isTrue);
      expect(bin['d2'], isFalse);
      expect(bin['d9'], isFalse);
      expect(bin['separator'], isFalse);
      expect(bin['sciexp'], isFalse);
      expect(bin['plus'], isTrue);
      final oct = enabled(8);
      expect(oct['d7'], isTrue);
      expect(oct['d8'], isFalse);
      final hex = enabled(16);
      expect(hex['d9'], isTrue);
      expect(hex['separator'], isFalse);
      expect(enabled(10).values.every((e) => e), isTrue);
    });

    test('More is 2×6, every key a pair', () {
      expect(ids(morePage), [
        'ncr',
        'gcd',
        'mod',
        'floor',
        'min',
        'factorial',
        'sinh',
        'cosh',
        'tanh',
        'funcf',
        'funcg',
        'funch',
      ]);
      final shifted = {
        for (final spec in morePage.expand((r) => r))
          if (spec.shifted != null) spec.id: spec.shifted!.action,
      };
      expect(shifted, {
        'ncr': const FuncAction(BuiltinRef('nPr')),
        'gcd': const FuncAction(BuiltinRef('lcm')),
        'mod': const FuncAction(BuiltinRef('div')),
        'floor': const FuncAction(BuiltinRef('ceil')),
        'min': const FuncAction(BuiltinRef('max')),
        'factorial': const FuncAction(BuiltinRef('rand')),
        'sinh': const FuncAction(BuiltinRef('asinh')),
        'cosh': const FuncAction(BuiltinRef('acosh')),
        'tanh': const FuncAction(BuiltinRef('atanh')),
        'funcf': const DefineFunctionAction('f'),
        'funcg': const DefineFunctionAction('g'),
        'funch': const DefineFunctionAction('h'),
      });
    });

    test('function actions carry builtin IDs', () {
      KeySpec find(List<List<KeySpec>> page, String id) =>
          withShifted(page).singleWhere((s) => s.id == id);
      expect(find(stdPage, 'sin').action, const FuncAction(BuiltinRef('sin')));
      expect(
        find(stdPage, 'asin').action,
        const FuncAction(BuiltinRef('asin')),
      );
      expect(
        find(stdPage, 'logbase').action,
        const FuncAction(BuiltinRef('log_base')),
      );
      expect(find(morePage, 'lcm').action, const FuncAction(BuiltinRef('lcm')));
      expect(find(morePage, 'ncr').action, const FuncAction(BuiltinRef('nCr')));
      expect(find(stdPage, 'expe').action, const ExpEAction());
      expect(find(stdPage, 'square').action, const SquareAction());
      expect(find(stdPage, 'inverse').action, const InverseAction());
      final sys = sysPage(radix: 16);
      expect(find(sys, 'hex').action, const DisplayBaseAction(16));
      expect(find(sys, 'hf').action, const BaseDigitAction('f'));
    });

    test('inverse labels are name + ⁻¹ (upright text)', () {
      final label = findLabel(stdPage, 'asin') as TextLabel;
      expect(label.text, 'sin⁻¹');
      expect(label.italic, isFalse);
    });
  });

  group('names', () {
    test('22 allowed names without reserved ones, alphabetical', () {
      final names = allowedDefinitionNames;
      expect(names.length, 22);
      for (final r in ['e', 'x', 't', 'i']) {
        expect(names, isNot(contains(r)));
      }
      expect(names, contains('y'));
      expect(names, orderedEquals([...names]..sort()));
    });

    test('suggestion orders start as in the concept', () {
      expect(varProposalOrder.take(7), ['a', 'b', 'c', 'd', 'k', 'm', 'n']);
      expect(funcProposalOrder.take(6), ['f', 'g', 'h', 'p', 'q', 'r']);
      expect(varProposalOrder.toSet(), allowedDefinitionNames.toSet());
      expect(funcProposalOrder.toSet(), allowedDefinitionNames.toSet());
    });

    test('firstFreeName suggests a or f', () {
      expect(firstFreeName(Workspace.empty, varProposalOrder), 'a');
      expect(firstFreeName(Workspace.empty, funcProposalOrder), 'f');
    });

    test('firstFreeName skips names in use', () {
      final ws = Workspace(
        variables: {
          'a': VariableDef(
            name: 'a',
            source: const MathRow(),
            value: RationalValue.fromInt(1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        },
        functions: {
          'f': FunctionDef(
            name: 'f',
            body: const MathRow(),
            colorIndex: 0,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        },
      );
      expect(firstFreeName(ws, varProposalOrder), 'b');
      expect(firstFreeName(ws, funcProposalOrder), 'g');
    });

    test('firstFreeName is null when all are taken', () {
      final ws = Workspace(
        variables: {
          for (final name in allowedDefinitionNames)
            name: VariableDef(
              name: name,
              source: const MathRow(),
              value: RationalValue.fromInt(1),
              updatedAt: DateTime(2026, 1, 1),
            ),
        },
      );
      expect(firstFreeName(ws, varProposalOrder), isNull);
    });
  });
}

KeyLabel findLabel(List<List<KeySpec>> page, String id) =>
    withShifted(page).singleWhere((s) => s.id == id).label;
