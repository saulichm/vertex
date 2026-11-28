import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/graph_render/graph_controller.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex_math/vertex_math.dart';

FunctionDef fn(String name, MathRow body) => FunctionDef(
  name: name,
  body: body,
  colorIndex: 0,
  visible: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

void main() {
  group('DoD 12.3: sampling budget (5 functions)', () {
    test('evaluations stay linear', () {
      var evals = 0;
      CompiledFn counting(CompiledFn inner) => (x) {
        evals++;
        return inner(x);
      };
      final compiled = <String, CompiledFn>{
        'f': counting((x) => x * x - 2),
        'g': counting(math.sin),
        'h': counting((x) => 1 / x),
        'p': counting((x) => math.sqrt(x * x + 1)),
        'q': counting((x) => x * x * x - 3 * x),
      };
      final c = GraphCanvasController();
      addTearDown(c.dispose);
      c.updateState(
        size: const Size(800, 600),
        definitions: {
          for (final name in compiled.keys)
            name: fn(name, MathRow([const CharNode('x')])),
        },
        functions: GraphFunctions(compiled: compiled),
        edit: const GraphEditState(),
        colors: VxColors.light,
      );
      expect(c.currentCurves, hasLength(5));
      // ~400 points per curve at a 2 px step; a generous bound against
      // quadratic behavior (adaptive refinement at poles).
      expect(evals, lessThan(20000));
      // No wall-clock bound: it depends on the load of the machine. The
      // count above is deterministic, and a hang hits the test timeout. A
      // real 60 fps measurement needs profile mode on a device.
    });
  });
}
