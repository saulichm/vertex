import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/graph_render/grid.dart';

void main() {
  group('GridMath.majorStep', () {
    test('step from {1, 2, 5} × 10^k', () {
      var units = 1e-9;
      while (units < 1e9) {
        final step = GridMath.majorStep(units);
        final mag = math.pow(10, (math.log(step) / math.ln10).floor());
        final factor = step / mag;
        expect(
          [1.0, 2.0, 5.0, 10.0].any((f) => (factor - f).abs() < 1e-9),
          isTrue,
          reason: 'units=$units step=$step',
        );
        units *= math.pow(10, 0.25);
      }
    });

    test('spacing mostly in [72, 160] dp, never absurd', () {
      var units = 1e-9;
      var inside = 0;
      var total = 0;
      while (units < 1e9) {
        final px = GridMath.majorStep(units) / units;
        expect(px, greaterThanOrEqualTo(60), reason: 'units=$units');
        expect(px, lessThanOrEqualTo(200), reason: 'units=$units');
        if (px >= 72 && px <= 160) inside++;
        total++;
        units *= math.pow(10, 0.1);
      }
      // The 2→5 gap only hits a few zoom levels.
      expect(inside / total, greaterThan(0.9));
    });
  });

  group('GridMath degree steps (DEG + trigonometric function)', () {
    test('major step from 15°, 30°, 45°, 90°, 180°, 360°, 720°', () {
      // Phone (390 dp, ±360°): 90° would be 49 dp → 180°.
      expect(GridMath.majorStepDegrees(720 / 390), 180);
      // Tablet (800 dp, ±360°): 90° = 111 dp.
      expect(GridMath.majorStepDegrees(720 / 800), 90);
      // Zoomed in: 15°/30°.
      expect(GridMath.majorStepDegrees(0.2), 30);
    });

    test('outside the degree range like majorStep', () {
      expect(GridMath.majorStepDegrees(0.01), GridMath.majorStep(0.01));
      expect(GridMath.majorStepDegrees(100), GridMath.majorStep(100));
    });

    test('minor step: 90° → 30°, 180° → 45°, otherwise like minorStep', () {
      expect(GridMath.minorStepDegrees(90), 30);
      expect(GridMath.minorStepDegrees(180), 45);
      expect(GridMath.minorStepDegrees(15), 5);
      expect(GridMath.minorStepDegrees(2), GridMath.minorStep(2));
    });
  });

  group('GridMath.minorStep', () {
    test('factor 2 → /4, otherwise /5', () {
      expect(GridMath.minorStep(2), 0.5);
      expect(GridMath.minorStep(20), 5);
      expect(GridMath.minorStep(1), closeTo(0.2, 1e-12));
      expect(GridMath.minorStep(5), 1);
      expect(GridMath.minorStep(10), 2);
    });
  });

  group('GridMath.lines', () {
    test('multiples in the range', () {
      final lines = GridMath.lines(-10, 10, 5);
      expect(lines, [-10.0, -5.0, 0.0, 5.0, 10.0]);
    });

    test('no -0.0', () {
      final lines = GridMath.lines(-1, 1, 0.5);
      expect(lines.any((v) => v.isNegative && v == 0), isFalse);
      expect(lines, contains(0.0));
    });
  });

  group('GridMath.label', () {
    test('integers without decimals, long minus', () {
      expect(GridMath.label(-4, 2, ','), '−4');
      expect(GridMath.label(0, 1, ','), '0');
    });

    test('decimal places by step, local separator', () {
      expect(GridMath.label(0.5, 0.5, ','), '0,5');
      expect(GridMath.label(2.5, 0.5, '.'), '2.5');
      expect(GridMath.label(1, 0.5, ','), '1');
    });

    test('scientific from 1e6 and below 1e-3', () {
      expect(GridMath.label(2000000, 1000000, ','), '2×10⁶');
      expect(GridMath.label(-3000000, 1000000, ','), '−3×10⁶');
      expect(GridMath.label(0.00005, 0.00001, '.'), '5×10⁻⁵');
      expect(GridMath.label(0.001, 0.001, ','), '0,001');
    });

    test('exact powers of ten (rounding of log)', () {
      expect(GridMath.label(1e6, 1e6, ','), '1×10⁶');
      expect(GridMath.label(1e9, 1e9, ','), '1×10⁹');
      expect(GridMath.label(1e15, 1e15, ','), '1×10¹⁵');
      expect(GridMath.label(-1e12, 1e12, ','), '−1×10¹²');
      expect(GridMath.label(1e-4, 1e-4, '.'), '1×10⁻⁴');
      expect(GridMath.label(1e-7, 1e-7, '.'), '1×10⁻⁷');
      expect(GridMath.label(1000, 1000, ','), '1000');
      for (var k = -12; k <= 15; k++) {
        final v = double.parse('1e$k');
        expect(GridMath.label(v, v, '.'), isNot(contains('10×')));
      }
    });

    test('far from the origin neighbouring lines keep distinct labels', () {
      void expectDistinct(double center, double unitsPerPx) {
        final step = GridMath.majorStep(unitsPerPx);
        final lines = GridMath.lines(
          center - unitsPerPx * 200,
          center + unitsPerPx * 200,
          step,
        );
        final labels = [for (final v in lines) GridMath.label(v, step, '.')];
        expect(lines.length, greaterThan(2));
        expect(labels.toSet().length, labels.length, reason: '$labels');
      }

      expectDistinct(1e6, 0.05);
      expectDistinct(2.5e6, 0.05);
      expectDistinct(1e7, 5);
      expectDistinct(-1e6, 0.5);
      expectDistinct(0.0005, 1e-10);
      expectDistinct(1e20, 1e12);
      expect(GridMath.label(1000005, 5, '.'), '1000005');
      expect(GridMath.label(-2500010, 5, '.'), '−2500010');
    });

    test('large powers of ten do not overflow', () {
      expect(GridMath.label(1e20, 1e14, '.'), '1×10²⁰');
      expect(GridMath.label(2.5e19, 5e18, '.'), '2.5×10¹⁹');
    });
  });
}
