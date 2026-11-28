import 'dart:ui';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/graph_render/graph_controller.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex_math/vertex_math.dart';

FunctionDef fn(String name, MathRow body, {bool visible = true}) => FunctionDef(
  name: name,
  body: body,
  colorIndex: 0,
  visible: visible,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

void main() {
  const size = Size(800, 600);

  GraphCanvasController controller() => GraphCanvasController();

  void update(
    GraphCanvasController c, {
    Map<String, FunctionDef> definitions = const {},
    Map<String, CompiledFn> compiled = const {},
    GraphEditState edit = const GraphEditState(),
  }) => c.updateState(
    size: size,
    definitions: definitions,
    functions: GraphFunctions(compiled: compiled),
    edit: edit,
    colors: VxColors.light,
  );

  group('GraphCanvasController', () {
    test('samples curves with a path', () {
      final c = controller();
      addTearDown(c.dispose);
      update(
        c,
        definitions: {
          'f': fn('f', MathRow(const [CharNode('x')])),
        },
        compiled: {'f': (x) => x},
      );
      expect(c.currentCurves, hasLength(1));
      expect(c.currentCurves.first.path.getBounds().isEmpty, isFalse);
      expect(c.currentCurves.first.opacity, 1);
    });

    test('cache: identical path for an unchanged state', () {
      final c = controller();
      addTearDown(c.dispose);
      final defs = {
        'f': fn('f', MathRow(const [CharNode('x')])),
      };
      double f(double x) => x;
      update(c, definitions: defs, compiled: {'f': f});
      final first = c.currentCurves.first.path;
      update(c, definitions: defs, compiled: {'f': f});
      expect(identical(c.currentCurves.first.path, first), isTrue);
    });

    test('cache: a newly compiled function re-samples', () {
      // Same body, but e.g. a changed variable/DEG-RAD lives in the
      // new closure.
      final c = controller();
      addTearDown(c.dispose);
      final defs = {
        'f': fn('f', MathRow(const [CharNode('a'), CharNode('x')])),
      };
      update(c, definitions: defs, compiled: {'f': (x) => x});
      final first = c.currentCurves.first.path;
      update(c, definitions: defs, compiled: {'f': (x) => 2 * x});
      expect(identical(c.currentCurves.first.path, first), isFalse);
    });

    test('a new viewport re-samples', () {
      final c = controller();
      addTearDown(c.dispose);
      final defs = {
        'f': fn('f', MathRow(const [CharNode('x')])),
      };
      update(c, definitions: defs, compiled: {'f': (x) => x});
      final first = c.currentCurves.first.path;
      c.viewport.value = c.viewport.value.copyWith(centerX: 5);
      expect(identical(c.currentCurves.first.path, first), isFalse);
    });

    test('invalid draft: 40 % opacity', () {
      final c = controller();
      addTearDown(c.dispose);
      update(
        c,
        definitions: {
          'f': fn('f', MathRow(const [CharNode('x')])),
        },
        compiled: {'f': (x) => x},
        edit: const GraphEditState(name: 'f', valid: false),
      );
      expect(c.currentCurves.first.opacity, 0.4);
    });

    test('exceeding the budget degrades, the timer restores', () {
      FakeAsync().run((async) {
        final c = controller();
        addTearDown(c.dispose);
        c.budget = Duration.zero;
        final defs = {
          for (var i = 0; i < 10; i++)
            'f$i': fn('f$i', MathRow([CharNode('$i')])),
        };
        final compiled = {
          for (var i = 0; i < 10; i++) 'f$i': (double x) => x + i,
        };
        c.beginGesture();
        update(c, definitions: defs, compiled: compiled);
        expect(c.isDegraded, isTrue);
        c.endGesture();
        expect(c.isDegraded, isTrue);
        async.elapse(const Duration(milliseconds: 150));
        expect(c.isDegraded, isFalse);
      });
    });

    test('without a gesture no degradation despite a zero budget', () {
      final c = controller();
      addTearDown(c.dispose);
      c.budget = Duration.zero;
      update(
        c,
        definitions: {
          'f': fn('f', MathRow(const [CharNode('x')])),
        },
        compiled: {'f': (x) => x},
      );
      expect(c.isDegraded, isFalse);
    });

    test('selection widens the curve', () {
      final c = controller();
      addTearDown(c.dispose);
      c.updateState(
        size: size,
        definitions: {
          'f': fn('f', MathRow(const [CharNode('x')])),
          'g': fn('g', MathRow(const [CharNode('x')])),
        },
        functions: GraphFunctions(compiled: {'f': (x) => x, 'g': (x) => x + 1}),
        edit: const GraphEditState(),
        colors: VxColors.light,
        selected: 'g',
      );
      final byName = {for (final curve in c.currentCurves) curve.name: curve};
      expect(byName['f']!.width, 2.5);
      expect(byName['g']!.width, 3.5);
    });
  });

  group('hit test', () {
    test('hits near, misses far', () {
      final c = controller();
      addTearDown(c.dispose);
      update(
        c,
        definitions: {
          'f': fn('f', MathRow(const [CharNode('x')])),
        },
        compiled: {'f': (x) => 0},
      );
      // f(x) = 0: horizontal line through the middle of the image (y = 300).
      expect(c.hitTest(const Offset(400, 300), 16), 'f');
      expect(c.hitTest(const Offset(400, 310), 16), 'f');
      expect(c.hitTest(const Offset(400, 330), 16), isNull);
      expect(c.hitTest(const Offset(10, 10), 16), isNull);
    });

    test('the topmost curve wins', () {
      final c = controller();
      addTearDown(c.dispose);
      update(
        c,
        definitions: {
          'f': fn('f', MathRow(const [CharNode('x')])),
          'g': fn('g', MathRow(const [CharNode('x')])),
        },
        compiled: {'f': (x) => 0, 'g': (x) => 0},
      );
      expect(c.hitTest(const Offset(400, 300), 16), 'g');
    });

    test('without curves no hit', () {
      final c = controller();
      addTearDown(c.dispose);
      update(c);
      expect(c.hitTest(const Offset(400, 300), 16), isNull);
    });
  });
}
