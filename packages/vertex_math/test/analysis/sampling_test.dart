import 'dart:math' as math;
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// Standard viewport for sampling tests: x ∈ [-10, 10] on 800 px,
/// scale 1:1, y origin at 400 px.
List<Float32List> sample(
  CompiledFn f, {
  double xMin = -10,
  double xMax = 10,
  double widthPx = 800,
  double heightPx = 800,
}) {
  final units = (xMax - xMin) / widthPx;
  final originY = heightPx / 2;
  return sampleFunction(
    f,
    xMin: xMin,
    xMax: xMax,
    unitsPerPxX: units,
    yToPx: (y) => originY - y / units,
    viewHeightPx: heightPx,
  );
}

/// World x values of a polyline (px → world, computed back).
List<double> worldXs(
  Float32List poly, {
  double xMin = -10,
  double xMax = 10,
  double widthPx = 800,
}) {
  final units = (xMax - xMin) / widthPx;
  final xs = <double>[];
  for (var i = 0; i < poly.length; i += 2) {
    xs.add(xMin + poly[i] * units);
  }
  return xs;
}

void main() {
  group('B.5 gaps in the domain (sampling)', () {
    test('1/x: two polylines without a connection across the pole', () {
      final polys = sample((x) => 1 / x);
      expect(polys.length, 2);
      final left = worldXs(polys[0]);
      final right = worldXs(polys[1]);
      expect(left.every((x) => x < 0.01), isTrue);
      expect(right.every((x) => x > -0.01), isTrue);
      // No segment bridges the pole.
      for (final poly in polys) {
        final xs = worldXs(poly);
        for (var i = 0; i + 1 < xs.length; i++) {
          expect(xs[i] < -0.01 && xs[i + 1] > 0.01, isFalse);
        }
      }
    });

    test('tan(x): one polyline per period, no vertical lines', () {
      final polys = sample((x) => math.tan(x));
      final poles = [
        -5 * math.pi / 2,
        -3 * math.pi / 2,
        -math.pi / 2,
        math.pi / 2,
        3 * math.pi / 2,
        5 * math.pi / 2,
      ];
      // 5 full periods + 2 edge pieces.
      expect(polys.length, 7);
      for (final poly in polys) {
        final xs = worldXs(poly);
        for (var i = 0; i + 1 < xs.length; i++) {
          for (final p in poles) {
            expect(
              xs[i] < p - 0.01 && xs[i + 1] > p + 0.01,
              isFalse,
              reason: 'segment across pole $p',
            );
          }
        }
      }
    });

    test('sqrt(x): starts exactly at the boundary [0, 0.25 px]', () {
      final polys = sample((x) => math.sqrt(x));
      expect(polys.length, 1);
      final xs = worldXs(polys[0]);
      // 0.25 px = 0.25 * 0.025 units.
      expect(xs.first, greaterThanOrEqualTo(-1e-9));
      expect(xs.first, lessThanOrEqualTo(0.00625 + 1e-9));
    });

    test('floor(x): interruption at every integer', () {
      final polys = sample(
        (x) => x.floorToDouble(),
        xMin: -2,
        xMax: 2,
        widthPx: 800,
        heightPx: 400,
      );
      // Jumps at −2, −1, 0, 1, 2 (±2 lies in the sampling margin).
      expect(polys.length, 6);
      for (final poly in polys) {
        final xs = worldXs(poly, xMin: -2, xMax: 2, widthPx: 800);
        // Every polyline stays within one unit interval.
        final lo = xs.reduce(math.min);
        final hi = xs.reduce(math.max);
        expect(hi - lo, lessThanOrEqualTo(1.0 + 1e-6));
        for (final k in [-2.0, -1.0, 0.0, 1.0, 2.0]) {
          expect(lo < k - 0.01 && hi > k + 0.01, isFalse);
        }
      }
    });

    test('x²−2: continuous, one polyline', () {
      final polys = sample((x) => x * x - 2);
      expect(polys.length, 1);
      expect(polys[0].length, greaterThan(8));
    });

    test('constant: horizontal line', () {
      final polys = sample((x) => 3);
      expect(polys.length, 1);
      final ys = <double>{};
      for (var i = 1; i < polys[0].length; i += 2) {
        ys.add(polys[0][i]);
      }
      expect(ys.length, 1);
    });

    test('completely undefined: no curve', () {
      final polys = sample((x) => math.sqrt(-1 - x * x));
      expect(polys, isEmpty);
    });

    test('sin(1/x): no crash, terminates', () {
      final sw = Stopwatch()..start();
      final polys = sample(
        (x) => x == 0 ? double.nan : math.sin(1 / x),
        xMin: -1,
        xMax: 1,
      );
      sw.stop();
      expect(polys, isNotEmpty);
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });

    test('y values are clamped to [−4H, 5H]', () {
      final polys = sample((x) => 1 / x);
      for (final poly in polys) {
        for (var i = 1; i < poly.length; i += 2) {
          expect(poly[i], greaterThanOrEqualTo(-3200));
          expect(poly[i], lessThanOrEqualTo(4000));
        }
      }
    });

    test('throwing function: gap instead of a crash', () {
      final polys = sample((x) {
        if ((x - 1).abs() < 0.5) throw StateError('boom');
        return x;
      });
      expect(polys.length, 2);
    });
  });

  group('asymptote at a domain edge', () {
    // Phone-like view 400 × 700 px, 0.05 units per pixel, axis at 350 px.
    List<Float32List> view(CompiledFn f, double centerX, {double step = 2}) {
      const units = 0.05;
      return sampleFunction(
        f,
        xMin: centerX - 10,
        xMax: centerX + 10,
        unitsPerPxX: units,
        yToPx: (y) => 350 - y / units,
        viewHeightPx: 700,
        baseStepPx: step,
      );
    }

    double lowest(List<Float32List> polys) {
      var y = double.negativeInfinity;
      for (final p in polys) {
        for (var i = 1; i < p.length; i += 2) {
          if (p[i] > y) y = p[i];
        }
      }
      return y;
    }

    double highest(List<Float32List> polys) {
      var y = double.infinity;
      for (final p in polys) {
        for (var i = 1; i < p.length; i += 2) {
          if (p[i] < y) y = p[i];
        }
      }
      return y;
    }

    const pans = [0.0, 0.0137, 0.031, -0.049, 1.2345, 3.3333];

    test('ln x runs to the bottom edge at every pan position', () {
      double ln(double x) => x > 0 ? math.log(x) : double.nan;
      for (final pan in pans) {
        for (final step in [2.0, 4.0]) {
          expect(
            lowest(view(ln, pan, step: step)),
            greaterThanOrEqualTo(700),
            reason: 'pan $pan step $step',
          );
        }
      }
    });

    test('1/√x runs to the top edge at every pan position', () {
      double f(double x) => x > 0 ? 1 / math.sqrt(x) : double.nan;
      for (final pan in pans) {
        expect(highest(view(f, pan)), lessThanOrEqualTo(0), reason: '$pan');
      }
    });

    test('1/x with the pole exactly on a sample (DEG standard view)', () {
      // x ∈ [−360, 360] on 400 px: 0 is a sample, 1/0 is a gap.
      final polys = sampleFunction(
        (x) => 1 / x,
        xMin: -360,
        xMax: 360,
        unitsPerPxX: 1.8,
        yToPx: (y) => 350 - y / 0.05,
        viewHeightPx: 700,
      );
      expect(polys.length, 2);
      expect(highest(polys), lessThanOrEqualTo(0));
      expect(lowest(polys), greaterThanOrEqualTo(700));
    });

    test('the dive is one polyline without a break', () {
      double ln(double x) => x > 0 ? math.log(x) : double.nan;
      expect(view(ln, 0.0137).length, 1);
    });
  });

  group('evaluation budget', () {
    // 800 px at a base step of 2 px: 402 steps, 403 base samples, a
    // refinement budget of 40 evaluations per step.
    const baseSamples = 403;
    const refinement = 402 * 40;
    // Following a curve into an interruption has its own budget.
    const breaks = 2000;
    // The interval in progress still finishes its pending probes when
    // the budget runs out (the debt is carried into the next step).
    const overshoot = 100;

    int evaluations(double Function(double x) f) {
      var count = 0;
      sample((x) {
        count++;
        return f(x);
      });
      return count;
    }

    test('a smooth curve needs little more than the base samples', () {
      expect(evaluations(math.sin), lessThan(3 * baseSamples));
    });

    test('gaps everywhere stay within the budget', () {
      double root(double v) => v >= 0 ? math.sqrt(v) : double.nan;
      final limit = baseSamples + refinement + breaks + overshoot;
      for (final (name, f) in <(String, double Function(double))>[
        ('√sin(1e6·x)', (x) => root(math.sin(1e6 * x))),
        ('√(sin(1e6·x) − 0.9)', (x) => root(math.sin(1e6 * x) - 0.9)),
        ('√sin(1/x)', (x) => root(math.sin(1 / x))),
        ('ln sin(1000·x)', (x) => math.log(root(math.sin(1000 * x)))),
        ('1/sin(1000·x)', (x) => 1 / math.sin(1000 * x)),
      ]) {
        expect(evaluations(f), lessThanOrEqualTo(limit), reason: name);
      }
    });

    test('a single domain edge is still located precisely', () {
      // √(x − 2): the curve starts at the edge, not a pixel beside it.
      final polys = sample((x) => x >= 2 ? math.sqrt(x - 2) : double.nan);
      expect(polys, hasLength(1));
      expect(worldXs(polys.single).first, closeTo(2, 0.025 * 0.3));
    });
  });

  group('refinement effort and false breaks', () {
    // Phone-like view 400 × 700 px, 0.05 units per pixel.
    (List<Float32List>, int) run(
      CompiledFn f, {
      double units = 0.05,
      double step = 2,
      int maxDepth = 9,
      int perStep = 40,
    }) {
      var evals = 0;
      final polys = sampleFunction(
        (x) {
          evals++;
          return f(x);
        },
        xMin: 0.0137 - 200 * units,
        xMax: 0.0137 + 200 * units,
        unitsPerPxX: units,
        yToPx: (y) => 350 - y / units,
        viewHeightPx: 700,
        baseStepPx: step,
        maxDepth: maxDepth,
        evaluationsPerStep: perStep,
      );
      return (polys, evals);
    }

    test('reduced quality really reduces the work on hard curves', () {
      for (final f in <CompiledFn>[
        (x) => math.sin(200 * x),
        (x) => math.tan(1000 * x),
        (x) => x * math.sin(40 * x),
      ]) {
        final full = run(f).$2;
        final reduced = run(f, step: 4, maxDepth: 5, perStep: 8).$2;
        expect(reduced, lessThan(full / 3));
        expect(reduced, lessThan(1500));
        // Bounded at full quality as well: 40 per step plus the samples.
        expect(full, lessThan(202 * 42 + 2100));
      }
    });

    test('no refinement where the curve is off screen', () {
      expect(run((x) => math.exp(x * x * x)).$2, lessThan(1000));
      expect(run((x) => math.pow(x.abs(), x).toDouble()).$2, lessThan(1000));
    });

    test('a fast oscillation is not drawn as a clean slow wave', () {
      final polys = run((x) => math.sin(1000 * x)).$1;
      var crossings = 0;
      for (final p in polys) {
        for (var i = 3; i < p.length; i += 2) {
          if ((p[i - 2] - 350) * (p[i] - 350) < 0) crossings++;
        }
      }
      // True: about 6400. The midpoint probe produced 34.
      expect(crossings, greaterThan(500));
    });

    test('continuous curves are not cut where they are under-sampled', () {
      expect(run((x) => math.sin(100 * x)).$1, hasLength(1));
      expect(run((x) => math.sin(x * x), units: 0.3).$1, hasLength(1));
      expect(run((x) => x * x * math.sin(x), units: 1).$1, hasLength(1));
      expect(run((x) => 1e6 * x).$1, hasLength(1));
    });

    test('jumps and poles are still cut', () {
      expect(run((x) => x.floorToDouble()).$1.length, greaterThanOrEqualTo(20));
      expect(run(math.tan).$1, hasLength(7));
      expect(run((x) => x - x.floorToDouble()).$1.length, greaterThan(19));
    });
  });
}
