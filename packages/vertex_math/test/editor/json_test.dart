import 'dart:convert';

import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// JSON serialization: concept example, round trips, malformed input.
void main() {
  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  group('format', () {
    test('concept example 11.1', () {
      final row = MathRow([
        CharNode('2'),
        FractionNode(numerator: chars('1'), denominator: chars('x')),
        SupNode(exponent: chars('2')),
        FuncNode(function: const BuiltinRef('sin'), args: [const MathRow()]),
        ValueChipNode(value: RationalValue(BigInt.one, BigInt.from(3))),
      ]);
      final json = EditorJson.rowToJson(row);
      expect(
        jsonEncode(json),
        '{"t":"row","n":['
        '{"t":"c","v":"2"},'
        '{"t":"frac","num":{"t":"row","n":[{"t":"c","v":"1"}]},'
        '"den":{"t":"row","n":[{"t":"c","v":"x"}]}},'
        '{"t":"sup","e":{"t":"row","n":[{"t":"c","v":"2"}]}},'
        '{"t":"fn","id":"sin","a":[{"t":"row","n":[]}]},'
        '{"t":"chip","v":{"r":["1","3"]}}]}',
      );
      expect(EditorJson.rowFromJson(jsonDecode(jsonEncode(json))), row);
    });

    test('all node kinds round trip', () {
      final row = MathRow([
        CharNode('7'),
        SymbolNode(SymbolKind.pi),
        FractionNode(numerator: chars('1'), denominator: chars('2')),
        SupNode(exponent: chars('3')),
        RootNode(radicand: chars('x')),
        RootNode(index: chars('3'), radicand: chars('x')),
        ParenNode(content: chars('a')),
        AbsNode(content: chars('b')),
        FuncNode(
          function: const BuiltinRef('nCr'),
          args: [chars('5'), chars('2')],
        ),
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('2'),
          args: [chars('x')],
        ),
        SciExpNode(exponent: chars('4')),
        ValueChipNode(value: RealValue(0.5), sourceHistoryId: 'h9'),
      ]);
      final json = EditorJson.rowToJson(row);
      expect(EditorJson.rowFromJson(jsonDecode(jsonEncode(json))), row);
    });

    test('stored function nodes load and are written in the same form', () {
      // A stored document: a builtin, a user function and `log_base`
      // name their function by one string in "id".
      const stored =
          '{"t":"row","n":['
          '{"t":"fn","id":"sin","a":[{"t":"row","n":[{"t":"c","v":"x"}]}]},'
          '{"t":"fn","id":"user:f","a":[{"t":"row","n":[{"t":"c","v":"2"}]}]},'
          '{"t":"fn","id":"log_base","b":{"t":"row","n":[{"t":"c","v":"2"}]},'
          '"a":[{"t":"row","n":[{"t":"c","v":"8"}]}]},'
          '{"t":"fn","id":"rand","a":[]}]}';
      final row = EditorJson.rowFromJson(jsonDecode(stored));
      expect(
        row,
        MathRow([
          FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
          FuncNode(function: const UserFunctionRef('f'), args: [chars('2')]),
          FuncNode(
            function: const BuiltinRef('log_base'),
            base: chars('2'),
            args: [chars('8')],
          ),
          const FuncNode(function: BuiltinRef('rand')),
        ]),
      );
      expect(jsonEncode(EditorJson.rowToJson(row)), stored);
    });

    test('state and cursor round trip', () {
      final state = EditorState(
        root: chars('1+2'),
        cursor: Cursor(EditorPath(), 2),
        markedStructure: EditorPath([const PathStep(0, 0)]),
      );
      final json = EditorJson.stateToJson(state);
      expect(EditorJson.stateFromJson(jsonDecode(jsonEncode(json))), state);
      expect(EditorJson.cursorToJson(Cursor(EditorPath(), 1)), {
        'p': [],
        'i': 1,
      });
      final bare = EditorJson.stateToJson(EditorState.empty());
      expect(bare.containsKey('mark'), isFalse);
      expect(EditorJson.stateFromJson(bare), EditorState.empty());
    });
  });

  group('malformed input', () {
    void throwsFormat(Object? json) {
      expect(() => EditorJson.rowFromJson(json), throwsFormatException);
    }

    test('not an object, wrong tag, not a list', () {
      throwsFormat(null);
      throwsFormat(7);
      throwsFormat('row');
      throwsFormat({'t': 'c', 'v': '1'});
      throwsFormat({'t': 'row'});
      throwsFormat({'t': 'row', 'n': {}});
      throwsFormat({
        't': 'row',
        'n': [
          {'t': 'c'},
        ],
      });
      throwsFormat({
        't': 'row',
        'n': [
          {'t': 'c', 'v': '12'},
        ],
      });
      throwsFormat({
        't': 'row',
        'n': [
          {'t': 'c', 'v': 'A'},
        ],
      });
      throwsFormat({
        't': 'row',
        'n': [
          {'t': 'sym', 'v': 'rand'},
        ],
      });
      throwsFormat({
        't': 'row',
        'n': [
          {'t': 'nope'},
        ],
      });
      throwsFormat({
        't': 'row',
        'n': [
          {'t': 'c', 'v': '1'},
          5,
        ],
      });
    });

    test('key is not a string', () {
      throwsFormat({
        't': 'row',
        'n': [
          {7: 'c'},
        ],
      });
    });

    test('value errors', () {
      Object? chip(Object? v) => {
        't': 'row',
        'n': [
          {'t': 'chip', 'v': v},
        ],
      };
      throwsFormat(
        chip({
          'r': ['1'],
        }),
      );
      throwsFormat(
        chip({
          'r': ['x', '3'],
        }),
      );
      throwsFormat(
        chip({
          'r': ['1', '0'],
        }),
      );
      throwsFormat(chip({'d': 'halb'}));
      throwsFormat(chip({'d': double.infinity}));
      throwsFormat(chip({}));
      throwsFormat(chip(null));
      throwsFormat({
        't': 'row',
        'n': [
          {
            't': 'chip',
            'v': {
              'r': ['1', '3'],
            },
            's': 9,
          },
        ],
      });
    });

    test('path errors', () {
      void throwsCursor(Object? json) {
        expect(() => EditorJson.cursorFromJson(json), throwsFormatException);
      }

      throwsCursor({'p': [], 'i': 'x'});
      throwsCursor({
        'p': [
          [
            [0],
          ],
        ],
        'i': 0,
      });
      throwsCursor({
        'p': [
          [0, -1],
        ],
        'i': 0,
      });
      throwsCursor({'p': {}, 'i': 0});
      expect(
        () => EditorJson.stateFromJson({'root': {}}),
        throwsFormatException,
      );
    });

    test('value round trip (M5)', () {
      final values = [
        RationalValue(BigInt.from(3), BigInt.from(2)),
        RationalValue(BigInt.from(-7), BigInt.one),
        RealValue(0.5),
      ];
      for (final value in values) {
        expect(EditorJson.valueFromJson(EditorJson.valueToJson(value)), value);
      }
      // Large numerators survive as a string.
      final big = RationalValue(
        BigInt.parse('123456789012345678901234567890'),
        BigInt.one,
      );
      expect(EditorJson.valueFromJson(EditorJson.valueToJson(big)), big);
    });

    test('value errors (M5)', () {
      void throwsValue(Object? json) {
        expect(() => EditorJson.valueFromJson(json), throwsFormatException);
      }

      throwsValue({
        'r': ['1'],
      });
      throwsValue({
        'r': ['x', '1'],
      });
      throwsValue({
        'r': ['1', '0'],
      });
      throwsValue({'d': 'x'});
      throwsValue({'d': double.infinity});
      throwsValue({'x': 1});
      throwsValue('r');
    });
  });
}
