import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/design/colors.dart';
import 'package:vertex/graph_render/mini_graph.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

void main() {
  group('MiniGraph', () {
    testWidgets('renders 64×32 without errors', (tester) async {
      await pumpVx(
        tester,
        MiniGraph(
          body: MathRow([
            const CharNode('x'),
            SupNode(exponent: rowOf('2')),
            const CharNode('−'),
            const CharNode('2'),
          ]),
          color: VxColors.light.functionColor(0),
        ),
      );
      final box = tester.getSize(find.byType(MiniGraph));
      expect(box, const Size(64, 32));
      expect(find.byType(CustomPaint), findsWidgets);
    });

    test('DEG + trigonometric function: x span ±360 instead of ±10', () {
      final sinX = MathRow([
        FuncNode(function: const BuiltinRef('sin'), args: [rowOf('x')]),
      ]);
      expect(
        miniGraphHalfSpan(
          body: sinX,
          functions: const {},
          angleMode: AngleMode.deg,
        ),
        360,
      );
      expect(
        miniGraphHalfSpan(
          body: sinX,
          functions: const {},
          angleMode: AngleMode.rad,
        ),
        10,
      );
      expect(
        miniGraphHalfSpan(
          body: rowOf('x'),
          functions: const {},
          angleMode: AngleMode.deg,
        ),
        10,
      );
      // Through a called function: g(x) = f(x) with f(x) = sin(x).
      expect(
        miniGraphHalfSpan(
          body: MathRow([
            FuncNode(function: const UserFunctionRef('f'), args: [rowOf('x')]),
          ]),
          functions: {
            'f': FunctionDef(
              name: 'f',
              body: sinX,
              colorIndex: 0,
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          },
          angleMode: AngleMode.deg,
        ),
        360,
      );
    });

    // 6^x leaves the fitted y range: without the clip the curve ran on
    // above the card to the edge of the screen.
    testWidgets('a steep curve ends at the edge of the graph', (tester) async {
      await pumpVx(
        tester,
        MiniGraph(
          body: MathRow([const CharNode('6'), SupNode(exponent: rowOf('x'))]),
          color: VxColors.light.functionColor(0),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(MiniGraph),
          matching: find.byType(CustomPaint),
        ),
        paints..clipRect(rect: const Rect.fromLTWH(0, 0, 64, 32)),
      );
    });

    testWidgets('a broken body stays empty (no crash)', (tester) async {
      await pumpVx(
        tester,
        MiniGraph(
          body: MathRow(const [CharNode('a')]),
          color: VxColors.light.functionColor(0),
        ),
      );
      expect(find.byType(MiniGraph), findsOneWidget);
    });

    testWidgets('a body change repaints (state stays)', (tester) async {
      Widget frame(MathRow body, Color color) => ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MiniGraph(body: body, color: color),
          ),
        ),
      );
      await tester.pumpWidget(
        frame(rowOf('x'), VxColors.light.functionColor(0)),
      );
      await tester.pump();
      final state = tester.state(find.byType(MiniGraph));
      await tester.pumpWidget(
        frame(rowOf('2x'), VxColors.light.functionColor(1)),
      );
      await tester.pump();
      // Same state (new image in the same slot), no crash.
      expect(tester.state(find.byType(MiniGraph)), same(state));
    });

    testWidgets('a changed variable repaints, an unrelated rebuild does not', (
      tester,
    ) async {
      Object? pictureOf() {
        final paint = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(MiniGraph),
            matching: find.byType(CustomPaint),
          ),
        );
        // ignore: avoid_dynamic_calls
        return (paint.painter as dynamic).picture;
      }

      await pumpVx(
        tester,
        MiniGraph(body: rowOf('ax'), color: VxColors.light.functionColor(0)),
      );
      final container = containerOf(tester);
      container
          .read(workspaceProvider.notifier)
          .defineVariable('a', rowOf('1'), RationalValue.fromInt(1));
      await tester.pump();
      final first = pictureOf();
      expect(first, isNotNull);
      // Unrelated: a new result (the body does not use ans).
      container.read(historyProvider.notifier).setAns(RationalValue.fromInt(5));
      await tester.pump();
      expect(identical(pictureOf(), first), isTrue);
      // a = −1 flips the line: the thumbnail must follow.
      container
          .read(workspaceProvider.notifier)
          .defineVariable('a', rowOf('−1'), RationalValue.fromInt(-1));
      await tester.pump();
      expect(identical(pictureOf(), first), isFalse);
    });
  });
}
