import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/graph_render/overlay_painter.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

/// Overlay painter of the pumped canvas.
OverlayPainter overlayOf(WidgetTester tester) {
  final finder = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is OverlayPainter,
  );
  return (tester.widget<CustomPaint>(finder).painter! as OverlayPainter);
}

Future<ProviderContainer> pumpCanvasWithPois(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        poiProvider.overrideWithValue(
          AsyncValue.data([
            const Poi(type: PoiType.zero, x: -1.414, y: 0),
            const Poi(type: PoiType.zero, x: 1.414, y: 0),
          ]),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: reduced
            ? (context, routeChild) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: routeChild!,
              )
            : null,
        home: const Scaffold(body: GraphCanvas()),
      ),
    ),
  );
  await tester.pump();
  final container = containerOf(tester);
  container
      .read(workspaceProvider.notifier)
      .defineFunction('f', MathRow([const CharNode('x')]));
  container.read(graphSelectionProvider.notifier).select('f', 0);
  await tester.pump();
  return container;
}

void main() {
  group('poiAppearScales', () {
    test('empty stays empty', () {
      expect(poiAppearScales(bornMs: [], nowMs: 100), isEmpty);
    });

    test('start at 0, end at 1', () {
      expect(poiAppearScales(bornMs: [0], nowMs: 0), [moreOrLessEquals(0)]);
      expect(poiAppearScales(bornMs: [0], nowMs: 1000), [moreOrLessEquals(1)]);
    });

    test('the second point starts 20 ms later', () {
      // Point 0 already visible at t=20, point 1 just at 0.
      final scales = poiAppearScales(bornMs: [0, 0], nowMs: 20);
      expect(scales[0], greaterThan(0));
      expect(scales[1], moreOrLessEquals(0));
    });

    test('clamped before birth', () {
      expect(poiAppearScales(bornMs: [100], nowMs: 0), [moreOrLessEquals(0)]);
    });

    test('at most 200 ms in total', () {
      // 8 points: last start 140 ms + 60 ms duration = 200 ms.
      final born = List.filled(8, 0.0);
      final scales = poiAppearScales(bornMs: born, nowMs: 200);
      for (final s in scales) {
        expect(s, moreOrLessEquals(1));
      }
      final early = poiAppearScales(bornMs: born, nowMs: 199);
      expect(early.last, lessThan(1));
    });
  });

  group('reconcilePoiBorn', () {
    const max = Poi(type: PoiType.maximum, x: 1.5707963, y: 1);

    test('a new POI gets the current time, a gone one is dropped', () {
      final born = <Poi, double>{};
      expect(reconcilePoiBorn(born, const [max], nowMs: 100), isTrue);
      expect(born[max], 100);
      expect(reconcilePoiBorn(born, const [], nowMs: 200), isFalse);
      expect(born, isEmpty);
    });

    test('the same extremum with rounding differences keeps its time', () {
      final born = <Poi, double>{max: 100};
      const again = Poi(type: PoiType.maximum, x: 1.5707963268, y: 1);
      final changed = reconcilePoiBorn(
        born,
        const [again],
        nowMs: 500,
        toleranceX: 0.025,
        toleranceY: 0.025,
      );
      expect(changed, isFalse);
      expect(born, {again: 100.0});
    });

    test('another type or a distant point is new', () {
      final born = <Poi, double>{max: 100};
      const zero = Poi(type: PoiType.zero, x: 1.5707963, y: 1);
      const far = Poi(type: PoiType.maximum, x: 7.85, y: 1);
      final changed = reconcilePoiBorn(
        born,
        const [zero, far],
        nowMs: 500,
        toleranceX: 0.025,
        toleranceY: 0.025,
      );
      expect(changed, isTrue);
      expect(born[zero], 500);
      expect(born[far], 500);
    });
  });

  group('POI appearance (canvas)', () {
    testWidgets('scales run 0 → 1', (tester) async {
      await pumpCanvasWithPois(tester);
      expect(overlayOf(tester).poiScale, [0, 0]);
      await tester.pump(const Duration(milliseconds: 100));
      final mid = overlayOf(tester).poiScale;
      expect(mid[0], inInclusiveRange(0, 1));
      expect(mid[1], inInclusiveRange(0, 1));
      // Staggering: point 0 is further along than point 1.
      expect(mid[0], greaterThan(mid[1]));
      await tester.pump(const Duration(milliseconds: 200));
      expect(overlayOf(tester).poiScale, [1, 1]);
      // The ticker ends itself (no open timer).
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion shows everything at once', (tester) async {
      await pumpCanvasWithPois(tester, reduced: true);
      expect(overlayOf(tester).poiScale, [1, 1]);
      await tester.pumpAndSettle();
    });
  });
}
