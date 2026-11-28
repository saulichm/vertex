import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

/// x² − 2 as an editor row.
MathRow xSquaredMinus2() => MathRow([
  const CharNode('x'),
  SupNode(exponent: rowOf('2')),
  const CharNode('−'),
  const CharNode('2'),
]);

/// Analysis runner that fails the way an isolate does.
Future<R> failingRunner<R>(
  R Function(Map<String, Object?> payload) entry,
  Map<String, Object?> payload,
) async => throw StateError('private input');

/// A row that throws as soon as it is read.
final class _BrokenNodes extends ListBase<MathNode> {
  @override
  int get length => throw StateError('private input');

  @override
  set length(int value) => throw UnimplementedError();

  @override
  MathNode operator [](int index) => throw StateError('private input');

  @override
  void operator []=(int index, MathNode value) => throw UnimplementedError();
}

void main() {
  ProviderContainer container() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  /// Captures what [body] logs through `debugPrint`.
  Future<String> logged(Future<void> Function() body) async {
    final lines = <String>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
    try {
      await body();
    } finally {
      debugPrint = original;
    }
    return lines.join('\n');
  }

  group('failures are handled and logged without their text', () {
    test('POI analysis: no POIs instead of an error', () async {
      final c = ProviderContainer(
        overrides: [analysisRunnerProvider.overrideWithValue(failingRunner)],
      );
      addTearDown(c.dispose);
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      c.read(graphSelectionProvider.notifier).select('f', 2);
      late List<Poi> pois;
      final log = await logged(() async {
        pois = await c.read(poiProvider.future);
      });
      expect(pois, isEmpty);
      expect(c.read(poiProvider).hasError, isFalse);
      expect(log, contains('POI analysis failed: StateError'));
      expect(log, contains('analysis_test.dart'));
      expect(log, isNot(contains('private input')));
    });

    test('auto-fit: no viewport instead of an error', () async {
      GraphViewport? viewport;
      final log = await logged(() async {
        viewport = await autoFitViewport(
          bodies: {'f': xSquaredMinus2()},
          variables: const {},
          angleMode: AngleMode.rad,
          ans: RationalValue.fromInt(0),
          size: const Size(800, 600),
          run: failingRunner,
        );
      });
      expect(viewport, isNull);
      expect(log, contains('Auto-fit failed: StateError'));
      expect(log, isNot(contains('private input')));
    });

    test('compiling: no function instead of an error', () async {
      CompiledFn? fn = (x) => x;
      final log = await logged(() async {
        fn = compileExpression(
          body: MathRow(_BrokenNodes()),
          env: Environment.empty,
          angleMode: AngleMode.rad,
          ans: RationalValue.fromInt(0),
        );
      });
      expect(fn, isNull);
      expect(log, contains('Compiling a graph function failed: StateError'));
      expect(log, isNot(contains('private input')));
    });

    test('an error the engine reports is not logged', () async {
      CompiledFn? fn = (x) => x;
      final log = await logged(() async {
        fn = compileExpression(
          body: rowOf('x+'),
          env: Environment.empty,
          angleMode: AngleMode.rad,
          ans: RationalValue.fromInt(0),
        );
      });
      expect(fn, isNull);
      expect(log, isEmpty);
    });
  });

  // Real zone (no testWidgets): debounce and isolate run for real.
  group('poiProvider', () {
    test('analyzes the selection in the isolate', () async {
      final c = container();
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      c.read(graphSelectionProvider.notifier).select('f', 2);
      final pois = await c.read(poiProvider.future);
      expect(pois.where((p) => p.type == PoiType.zero), hasLength(2));
      expect(pois.where((p) => p.type == PoiType.minimum), hasLength(1));
      expect(pois.where((p) => p.type == PoiType.yIntercept), hasLength(1));
    });

    test('moving the trace does not restart the analysis', () async {
      final c = container();
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      c.read(graphSelectionProvider.notifier).select('f', 2);
      final sub = c.listen(poiProvider, (_, _) {});
      addTearDown(sub.close);
      final first = await c.read(poiProvider.future);
      c.read(graphSelectionProvider.notifier).setTrace(1);
      c
          .read(graphSelectionProvider.notifier)
          .select('f', 0.5, poi: first.first);
      final state = c.read(poiProvider);
      expect(state.isLoading, isFalse);
      expect(identical(state.value, first), isTrue);
    });

    test('intersections with visible functions', () async {
      final c = container();
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      c.read(workspaceProvider.notifier).defineFunction('g', rowOf('2x'));
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      c.read(graphSelectionProvider.notifier).select('f', 0);
      final pois = await c.read(poiProvider.future);
      final cuts = pois.where((p) => p.type == PoiType.intersection).toList();
      expect(cuts, hasLength(2));
      expect(cuts.every((p) => p.other == 'g'), isTrue);
    });

    test('empty without a selection', () async {
      final c = container();
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      expect(await c.read(poiProvider.future), isEmpty);
    });

    test('empty for a hidden selection', () async {
      final c = container();
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      c.read(workspaceProvider.notifier).toggleVisible('f');
      c.read(graphCanvasSizeProvider.notifier).set(const Size(800, 600));
      c.read(graphSelectionProvider.notifier).select('f', 2);
      expect(await c.read(poiProvider.future), isEmpty);
    });
  });

  group('autoFitViewport', () {
    test('fits POIs with a margin', () async {
      final viewport = await autoFitViewport(
        bodies: {'f': xSquaredMinus2()},
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(800, 600),
      );
      expect(viewport, isNotNull);
      // x: [−√2, √2] + 20 % per side.
      final spanX = 2 * math.sqrt2 * 1.4;
      expect(viewport!.unitsPerPxX, closeTo(spanX / 800, 1e-9));
      expect(viewport.centerX, closeTo(0, 1e-9));
      // y encloses the minimum (−2) and more.
      final ySpan = viewport.unitsPerPxY * 600;
      expect(ySpan, greaterThan(2));
      expect(viewport.centerY, lessThan(0));
    });

    test('e^x: the fitted viewport shows the curve', () async {
      final viewport = await autoFitViewport(
        bodies: {
          'f': MathRow([const CharNode('e'), SupNode(exponent: rowOf('x'))]),
        },
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(400, 700),
      );
      final view = PlotViewport.fromGraph(viewport!, const Size(400, 700));
      expect(view.yMin, lessThan(view.yMax));
      // e^0 = 1 lies inside the view.
      expect(view.xMin, lessThan(0));
      expect(view.xMax, greaterThan(0));
      expect(view.yMin, lessThan(1));
      expect(view.yMax, greaterThan(1));
    });

    test('a range beyond the zoom limit centers on an existing part', () async {
      // 10^300·x: the y range exceeds 1e12 units per pixel.
      final viewport = await autoFitViewport(
        bodies: {
          'f': MathRow([
            const CharNode('1'),
            const CharNode('0'),
            SupNode(exponent: rowOf('300')),
            const CharNode('x'),
          ]),
        },
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(400, 700),
      );
      expect(viewport, isNotNull);
      expect(viewport!.centerY.isFinite, isTrue);
      expect(viewport.unitsPerPxY, 1e12);
      final view = PlotViewport.fromGraph(viewport, const Size(400, 700));
      expect(view.yMin, lessThan(0));
      expect(view.yMax, greaterThan(0));
    });

    test('names restricts', () async {
      final viewport = await autoFitViewport(
        bodies: {'f': xSquaredMinus2(), 'g': rowOf('100')},
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(800, 600),
        names: const {'f'},
      );
      final both = await autoFitViewport(
        bodies: {'f': xSquaredMinus2(), 'g': rowOf('100')},
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(800, 600),
      );
      // With g (constant 100) the center is clearly higher.
      expect(viewport!.centerY, lessThan(both!.centerY));
    });

    test('a target may call an excluded user function', () async {
      final viaCall = await autoFitViewport(
        bodies: {
          'f': MathRow([
            FuncNode(function: const UserFunctionRef('g'), args: [rowOf('x')]),
          ]),
          'g': xSquaredMinus2(),
        },
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(800, 600),
        names: const {'f'},
      );
      final direct = await autoFitViewport(
        bodies: {'g': xSquaredMinus2()},
        variables: const {},
        angleMode: AngleMode.rad,
        ans: RationalValue.fromInt(0),
        size: const Size(800, 600),
      );
      expect(viaCall!.unitsPerPxX, closeTo(direct!.unitsPerPxX, 1e-12));
      expect(viaCall.centerY, closeTo(direct.centerY, 1e-12));
    });

    test('null without a size', () async {
      expect(
        await autoFitViewport(
          bodies: const {},
          variables: const {},
          angleMode: AngleMode.rad,
          ans: RationalValue.fromInt(0),
          size: Size.zero,
        ),
        isNull,
      );
    });
  });

  group('GraphSelectionNotifier', () {
    test('select/setTrace/clear', () {
      final c = container();
      final selection = c.read(graphSelectionProvider.notifier);
      expect(c.read(graphSelectionProvider), GraphSelection.none);
      selection.select('f', 1);
      expect(
        c.read(graphSelectionProvider),
        const GraphSelection(name: 'f', traceX: 1),
      );
      const poi = Poi(type: PoiType.zero, x: 1.4, y: 0);
      selection.setTrace(1.4, poi: poi);
      expect(c.read(graphSelectionProvider).poi, poi);
      selection.setTrace(1.5, clearPoi: true);
      expect(c.read(graphSelectionProvider).poi, isNull);
      selection.clear();
      expect(c.read(graphSelectionProvider), GraphSelection.none);
    });

    test('setTrace has no effect without a selection', () {
      final c = container();
      c.read(graphSelectionProvider.notifier).setTrace(1);
      expect(c.read(graphSelectionProvider), GraphSelection.none);
    });
  });

  group('graph functions and ans', () {
    test('a new result does not recompile functions that ignore ans', () {
      final c = container();
      c.read(workspaceProvider.notifier).defineFunction('f', xSquaredMinus2());
      final before = c.read(graphFunctionsProvider).compiled['f'];
      c.read(historyProvider.notifier).setAns(RationalValue.fromInt(7));
      final after = c.read(graphFunctionsProvider).compiled['f'];
      expect(before, isNotNull);
      expect(identical(before, after), isTrue);
    });

    test('a function that uses ans follows it', () {
      final c = container();
      final body = MathRow([
        const CharNode('x'),
        const CharNode('+'),
        const SymbolNode(SymbolKind.ans),
      ]);
      expect(bodyUsesAns(body), isTrue);
      expect(bodyUsesAns(xSquaredMinus2()), isFalse);
      c.read(workspaceProvider.notifier).defineFunction('f', body);
      c.read(historyProvider.notifier).setAns(RationalValue.fromInt(7));
      expect(c.read(graphFunctionsProvider).compiled['f']!(1), 8);
      c.read(historyProvider.notifier).setAns(RationalValue.fromInt(9));
      expect(c.read(graphFunctionsProvider).compiled['f']!(1), 10);
    });

    test('ans nested in a fraction is found', () {
      final body = MathRow([
        FractionNode(
          numerator: MathRow(const [SymbolNode(SymbolKind.ans)]),
          denominator: rowOf('x'),
        ),
      ]);
      expect(bodyUsesAns(body), isTrue);
    });
  });
}
