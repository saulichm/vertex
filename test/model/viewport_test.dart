import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/model/viewport.dart';

void main() {
  group('GraphViewport', () {
    test('standard: x in [-10, 10] across the width, 1:1, centered', () {
      final g = GraphViewport.standard(800);
      expect(g.centerX, 0);
      expect(g.centerY, 0);
      expect(g.unitsPerPxX, 0.025);
      expect(g.unitsPerPxY, 0.025);
      final view = PlotViewport.fromGraph(g, const Size(800, 600));
      expect(view.xMin, -10);
      expect(view.xMax, 10);
    });

    test('clamped respects the zoom limits', () {
      const g = GraphViewport(
        centerX: 0,
        centerY: 0,
        unitsPerPxX: 1e-13,
        unitsPerPxY: 1e13,
      );
      final c = g.clamped();
      expect(c.unitsPerPxX, 1e-12);
      expect(c.unitsPerPxY, 1e12);
    });

    test('clamped replaces non-finite values', () {
      const g = GraphViewport(
        centerX: double.nan,
        centerY: double.infinity,
        unitsPerPxX: double.nan,
        unitsPerPxY: double.infinity,
      );
      final c = g.clamped();
      expect(c.centerX, 0);
      expect(c.centerY, 0);
      expect(c.unitsPerPxX, 0.05);
      expect(c.unitsPerPxY, 1e12);
    });

    test('equality and copyWith', () {
      const a = GraphViewport(
        centerX: 1,
        centerY: 2,
        unitsPerPxX: 0.5,
        unitsPerPxY: 0.5,
      );
      expect(a.copyWith(centerX: 3).centerX, 3);
      expect(a, a.copyWith());
      expect(a.hashCode, a.copyWith().hashCode);
    });
  });

  group('PlotViewport', () {
    test('toScreen/toWorld are inverse', () {
      final view = PlotViewport.fromGraph(
        GraphViewport.standard(800),
        const Size(800, 600),
      );
      final screen = view.toScreen(3, -4);
      final (wx, wy) = view.toWorld(screen);
      expect(wx, moreOrLessEquals(3));
      expect(wy, moreOrLessEquals(-4));
    });

    test('the origin is in the middle', () {
      final view = PlotViewport.fromGraph(
        GraphViewport.standard(800),
        const Size(800, 600),
      );
      expect(view.toScreen(0, 0), const Offset(400, 300));
    });
  });
}
