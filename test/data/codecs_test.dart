import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/data/codecs.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  final varUpdated = DateTime.utc(2026, 1, 2, 3, 4, 5);
  final funcCreated = DateTime.utc(2026, 2, 3, 4, 5, 6);
  final funcUpdated = DateTime.utc(2026, 3, 4, 5, 6, 7);

  group('codecs settings', () {
    test('round trip with all fields', () {
      final settings = Settings(
        theme: ThemePreference.dark,
        appearanceChosen: true,
        formatMode: NumberFormatMode.sci,
        formatDigits: 9,
        separator: DecimalSeparatorPref.point,
        digitGrouping: false,
        preferFractions: true,
        angleMode: AngleMode.rad,
        angleStart: AngleStartPref.deg,
        haptics: false,
        graph: const GraphPrefs(showGrid: false, showLabels: false),
        seenTips: const {'sup-exit'},
        reviewAskedAt: DateTime.utc(2026, 12, 12, 9, 30),
      );
      expect(
        Codecs.settingsFromJson(Codecs.settingsToJson(settings)),
        settings,
      );
    });

    test('the time of the last rating request is optional', () {
      expect(
        Codecs.settingsFromJson(Codecs.settingsToJson(const Settings()))
            .reviewAskedAt,
        isNull,
      );
      expect(
        Codecs.settingsFromJson({'reviewAskedAt': 'yesterday'}).reviewAskedAt,
        isNull,
      );
      expect(
        Codecs.settingsFromJson({'reviewAskedAt': 5}).reviewAskedAt,
        isNull,
      );
    });

    test('unknown values fall back to defaults', () {
      final decoded = Codecs.settingsFromJson({
        'theme': 'neon',
        'formatMode': 'auto',
        'formatDigits': 99,
        'separator': 'comma',
        'grouping': 'ja',
        'haptics': true,
      });
      expect(decoded.theme, ThemePreference.system);
      expect(decoded.formatMode, NumberFormatMode.auto);
      expect(decoded.formatDigits, 6);
      expect(decoded.separator, DecimalSeparatorPref.comma);
      expect(decoded.digitGrouping, isTrue);
      expect(decoded.graph, const GraphPrefs());
      expect(decoded.seenTips, isEmpty);
    });

    test('wrong root throws', () {
      expect(() => Codecs.settingsFromJson(null), throwsFormatException);
      expect(() => Codecs.settingsFromJson([]), throwsFormatException);
    });

    test('viewport round trip', () {
      const settings = Settings(
        graph: GraphPrefs(
          lastViewport: GraphViewport(
            centerX: 1.5,
            centerY: -2.5,
            unitsPerPxX: 0.05,
            unitsPerPxY: 0.1,
          ),
        ),
      );
      expect(
        Codecs.settingsFromJson(Codecs.settingsToJson(settings)),
        settings,
      );
    });

    test('broken viewport becomes null', () {
      for (final viewport in [
        {'cx': 0, 'cy': 0, 'ux': 0, 'uy': 1},
        {'cx': 0, 'cy': 0, 'ux': 1, 'uy': double.infinity},
        {'cx': 'x', 'cy': 0, 'ux': 1, 'uy': 1},
        {'cx': 0, 'cy': 0, 'ux': 1e13, 'uy': 1},
        [1, 2, 3],
      ]) {
        final decoded = Codecs.settingsFromJson({
          'graph': {'grid': true, 'labels': true, 'viewport': viewport},
        });
        expect(decoded.graph.lastViewport, isNull);
      }
    });
  });

  group('codecs workspace', () {
    Workspace sample() => Workspace(
      variables: {
        'a': VariableDef(
          name: 'a',
          source: MathRow(const [CharNode('5')]),
          value: RationalValue.fromInt(5),
          updatedAt: varUpdated,
        ),
      },
      functions: {
        'f': FunctionDef(
          name: 'f',
          body: MathRow(const [CharNode('x')]),
          colorIndex: 3,
          visible: false,
          createdAt: funcCreated,
          updatedAt: funcUpdated,
        ),
      },
      revision: 7,
    );

    test('round trip', () {
      final ws = sample();
      expect(Codecs.workspaceFromJson(Codecs.workspaceToJson(ws)), ws);
    });

    test('a sound workspace reports nothing as left out', () {
      var dropped = 0;
      Codecs.workspaceFromJson(
        Codecs.workspaceToJson(sample()),
        onDropped: () => dropped++,
      );
      expect(dropped, 0);
    });

    test('damaged entries are left out and reported', () {
      final json = Codecs.workspaceToJson(sample())
        ..addAll({
          'variables': {
            'a':
                (Codecs.workspaceToJson(sample())['variables']
                    as Map<String, Object?>)['a'],
            'b': {'kaputt': true},
            'c': 'not an object',
          },
          'functions': {
            'f': {'kaputt': true},
          },
        });
      var dropped = 0;
      final decoded = Codecs.workspaceFromJson(
        json,
        onDropped: () => dropped++,
      );
      expect(decoded.variables.keys, ['a']);
      expect(decoded.functions, isEmpty);
      expect(decoded.revision, 7);
      // Variables `b` and `c`, function `f`.
      expect(dropped, 3);
    });

    test('a list of definitions of the wrong type is reported', () {
      var dropped = 0;
      final decoded = Codecs.workspaceFromJson({
        'variables': 'not an object',
        'functions': [1, 2],
      }, onDropped: () => dropped++);
      expect(decoded.variables, isEmpty);
      expect(decoded.functions, isEmpty);
      expect(dropped, 2);
    });

    test('functions with an unusable body or name are skipped', () {
      Map<String, Object?> function(MathRow body) => {
        'body': EditorJson.rowToJson(body),
        'colorIndex': 0,
        'visible': true,
        'createdAt': funcCreated.toIso8601String(),
        'updatedAt': funcUpdated.toIso8601String(),
      };
      final json = Codecs.workspaceToJson(sample())
        ..addAll({
          'functions': {
            'f': function(const MathRow([CharNode('x')])),
            // Empty body, dangling operator, unknown builtin.
            'g': function(const MathRow()),
            'h': function(const MathRow([CharNode('x'), CharNode('+')])),
            'k': function(
              const MathRow([
                FuncNode(
                  function: BuiltinRef('sec'),
                  args: [
                    MathRow([CharNode('x')]),
                  ],
                ),
              ]),
            ),
            // Reserved and malformed names.
            'e': function(const MathRow([CharNode('x')])),
            'sin': function(const MathRow([CharNode('x')])),
          },
        });
      var dropped = 0;
      final decoded = Codecs.workspaceFromJson(
        json,
        onDropped: () => dropped++,
      );
      expect(decoded.functions.keys, ['f']);
      expect(dropped, 5);
      // The environment can be built from whatever was loaded.
      expect(environmentOf(decoded).functions.keys, ['f']);
    });

    test('functions on a cycle are left out and reported', () {
      MathRow call(String name) => MathRow([
        FuncNode(
          function: UserFunctionRef(name),
          args: const [
            MathRow([CharNode('x')]),
          ],
        ),
      ]);
      FunctionDef def(String name, MathRow body) => FunctionDef(
        name: name,
        body: body,
        colorIndex: 0,
        createdAt: funcCreated,
        updatedAt: funcUpdated,
      );
      final ws = Workspace(
        functions: {
          'f': def('f', call('g')),
          'g': def('g', call('f')),
          'h': def('h', const MathRow([CharNode('x')])),
        },
      );
      var dropped = 0;
      final decoded = Codecs.workspaceFromJson(
        Codecs.workspaceToJson(ws),
        onDropped: () => dropped++,
      );
      expect(decoded.functions.keys, ['h']);
      expect(dropped, 2);
    });

    test('wrong root throws', () {
      expect(() => Codecs.workspaceFromJson(null), throwsFormatException);
    });
  });

  group('codecs history', () {
    HistoryState sample() {
      final one = HistoryEntry(
        id: '1',
        kind: HistoryKind.calculation,
        input: MathRow(const [CharNode('1')]),
        result: RealValue(0.5),
        angleMode: AngleMode.deg,
        display: DisplayOverride.fraction,
        createdAt: varUpdated,
      );
      final two = HistoryEntry(
        id: '2',
        kind: HistoryKind.functionDefinition,
        input: MathRow(const [CharNode('f')]),
        definedName: 'f',
        angleMode: AngleMode.rad,
        createdAt: funcUpdated,
      );
      return HistoryState(entries: [one, two], ans: RationalValue.fromInt(42));
    }

    test('round trip', () {
      final state = sample();
      expect(Codecs.historyFromJson(Codecs.historyToJson(state)), state);
    });

    test('a sound history reports nothing as left out', () {
      var dropped = 0;
      Codecs.historyFromJson(
        Codecs.historyToJson(sample()),
        onDropped: () => dropped++,
      );
      expect(dropped, 0);
    });

    test('damaged entries are left out and reported', () {
      var dropped = 0;
      final decoded = Codecs.historyFromJson({
        'ans': {'d': 1.5},
        'entries': [
          {'id': 'ok', 'kind': 'calculation', 'angleMode': 'deg'},
          {'id': 7, 'kind': 'calculation'},
          'not an object',
        ],
      }, onDropped: () => dropped++);
      // First entry without input → input missing → left out.
      expect(decoded.entries, isEmpty);
      expect(decoded.ans, RealValue(1.5));
      expect(dropped, 3);
    });

    test('a damaged ans and entries of the wrong type are reported', () {
      var dropped = 0;
      final decoded = Codecs.historyFromJson({
        'ans': {'kaputt': true},
        'entries': 'not a list',
      }, onDropped: () => dropped++);
      expect(decoded.entries, isEmpty);
      expect(decoded.ans, RationalValue.fromInt(0));
      expect(dropped, 2);
    });

    test('a missing ans is not damage', () {
      var dropped = 0;
      Codecs.historyFromJson({
        'entries': <Object?>[],
      }, onDropped: () => dropped++);
      expect(dropped, 0);
    });

    test('more than 1000 entries are truncated and reported', () {
      var dropped = 0;
      final decoded = Codecs.historyFromJson(onDropped: () => dropped++, {
        'entries': [
          for (var i = 0; i < 1005; i++)
            {
              'id': '$i',
              'kind': 'calculation',
              'input': {
                't': 'row',
                'n': [
                  {'t': 'c', 'v': '1'},
                ],
              },
              'angleMode': 'deg',
              'createdAt': '2026-01-01T00:00:00.000Z',
            },
        ],
      });
      expect(decoded.entries, hasLength(1000));
      expect(decoded.entries.first.id, '5');
      expect(decoded.entries.last.id, '1004');
      expect(dropped, 5);
    });

    test('wrong root throws', () {
      expect(() => Codecs.historyFromJson(null), throwsFormatException);
    });
  });
}
