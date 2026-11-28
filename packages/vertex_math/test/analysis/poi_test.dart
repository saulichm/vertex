import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// POI search in the standard range x ∈ [-10, 10] (800 px, 1:1).
List<Poi> pois(
  CompiledFn f, {
  double xMin = -10,
  double xMax = 10,
  double widthPx = 800,
  Map<String, CompiledFn> others = const {},
}) => findPois(
  f: f,
  xMin: xMin,
  xMax: xMax,
  unitsPerPxX: (xMax - xMin) / widthPx,
  centerX: (xMin + xMax) / 2,
  others: others,
);

List<Poi> ofType(List<Poi> pois, PoiType type) =>
    pois.where((p) => p.type == type).toList();

void main() {
  group('findPois zeros', () {
    test('x² − 2: ±√2 with |f| ≈ 0', () {
      final found = ofType(pois((x) => x * x - 2), PoiType.zero);
      expect(found, hasLength(2));
      expect(found[0].x, closeTo(-math.sqrt2, 1e-9));
      expect(found[1].x, closeTo(math.sqrt2, 1e-9));
      for (final p in found) {
        expect(p.y.abs(), lessThan(1e-9));
      }
    });

    test('tan: no poles as zeros', () {
      final found = ofType(pois(math.tan), PoiType.zero);
      // Real zeros at k·π in [-10, 10]: 7 of them.
      expect(found.length, inInclusiveRange(6, 8));
      for (final p in found) {
        expect(p.y.abs(), lessThan(1e-6));
        // No pole at π/2 + k·π.
        final k = (p.x / math.pi - 0.5).round();
        expect((p.x - (k + 0.5) * math.pi).abs(), greaterThan(0.1));
      }
    });

    test('1/x: no zero', () {
      final found = ofType(
        pois((x) => x == 0 ? double.nan : 1 / x),
        PoiType.zero,
      );
      expect(found, isEmpty);
    });

    test('exact grid zero is taken over', () {
      // f(-10 + 20·k/800) = 0 for k = 400 (x = 0).
      final found = ofType(pois((x) => x), PoiType.zero);
      expect(found, hasLength(1));
      expect(found.single.x, 0);
    });
  });

  group('findPois extrema', () {
    test('x²: minimum at 0 plus a double zero', () {
      final found = pois((x) => x * x);
      final minima = ofType(found, PoiType.minimum);
      expect(minima, hasLength(1));
      expect(minima.single.x, closeTo(0, 1e-9));
      expect(minima.single.y.abs(), lessThan(1e-12));
      final zeros = ofType(found, PoiType.zero);
      expect(zeros, hasLength(1));
      expect(zeros.single.x, closeTo(0, 1e-9));
    });

    test('−x²: maximum without a zero', () {
      final found = pois((x) => -x * x - 1);
      final maxima = ofType(found, PoiType.maximum);
      expect(maxima, hasLength(1));
      expect(maxima.single.x, closeTo(0, 1e-9));
      expect(ofType(found, PoiType.zero), isEmpty);
    });

    test('sin: extrema at π/2 + k·π', () {
      final found = pois(math.sin);
      final extrema = [
        ...ofType(found, PoiType.minimum),
        ...ofType(found, PoiType.maximum),
      ];
      // In [-10, 10]: 6 Extrema.
      expect(extrema.length, inInclusiveRange(5, 7));
      for (final p in extrema) {
        expect(p.y.abs(), closeTo(1, 1e-9));
      }
    });
  });

  group('findPois no extrema at poles, jumps and plateaus', () {
    List<Poi> extrema(CompiledFn f, {double shift = 0}) => [
      for (final p in findPois(
        f: f,
        xMin: -15 + shift,
        xMax: 15 + shift,
        unitsPerPxX: 0.05,
        centerX: shift,
      ))
        if (p.type == PoiType.minimum || p.type == PoiType.maximum) p,
    ];

    test('tan: none at the poles', () {
      expect(extrema(math.tan), isEmpty);
      expect(extrema(math.tan, shift: 0.0137), isEmpty);
    });

    test('1/x and 1/(x−1)²: none at the pole', () {
      expect(extrema((x) => 1 / x, shift: 0.0137), isEmpty);
      expect(extrema((x) => 1 / ((x - 1) * (x - 1)), shift: 0.0137), isEmpty);
    });

    test('1/sin: only the real extrema ±1', () {
      final found = extrema((x) => 1 / math.sin(x), shift: 0.0137);
      expect(found, isNotEmpty);
      expect(found.every((p) => (p.y.abs() - 1).abs() < 1e-9), isTrue);
    });

    test('floor, sign and min(x, 1): none on steps and plateaus', () {
      expect(extrema((x) => x.floorToDouble()), isEmpty);
      expect(extrema((x) => x.floorToDouble(), shift: 0.0137), isEmpty);
      expect(extrema((x) => x.sign, shift: 0.0137), isEmpty);
      expect(extrema((x) => math.min(x, 1), shift: 0.0137), isEmpty);
    });

    test('sawtooth x − floor(x): none at the jumps', () {
      expect(extrema((x) => x - x.floorToDouble(), shift: 0.0137), isEmpty);
    });

    test('kink |x| and a sharp peak stay', () {
      expect(extrema((x) => x.abs(), shift: 0.0137), hasLength(1));
      final peak = extrema((x) => 1 / (1e-6 + x * x), shift: 0.0137);
      expect(peak, hasLength(1));
      expect(peak.single.y, closeTo(1e6, 1));
    });
  });

  group('findPois extrema at round x', () {
    Poi extremum(CompiledFn f, {double shift = 0.0137}) =>
        findPois(
          f: f,
          xMin: -15 + shift,
          xMax: 15 + shift,
          unitsPerPxX: 0.05,
          centerX: shift,
        ).firstWhere(
          (p) =>
              (p.type == PoiType.minimum || p.type == PoiType.maximum) &&
              p.x.abs() < 1.5,
        );

    test('even functions: the extremum is at exactly 0', () {
      expect(extremum((x) => x * x - 2).x, 0);
      expect(extremum((x) => math.cos(x) - 1).x, 0);
      expect(extremum((x) => math.exp(-x * x)).x, 0);
      expect(extremum((x) => x * x * x * x + 1).x, 0);
      expect(extremum((x) => x.abs()).x, 0);
      expect(extremum((x) => 1 / (1 + x * x)).x, 0);
      expect(extremum((x) => x * x - 2, shift: 0).x, 0);
    });

    test('round non-zero x', () {
      expect(extremum((x) => x * x * x - 3 * x).x.abs(), 1);
      expect(extremum((x) => (x - 0.5) * (x - 0.5)).x, 0.5);
    });

    test('an extremum at an arbitrary x keeps its accuracy', () {
      final p = extremum((x) => math.cos(x - 1 / 3));
      expect(p.x, closeTo(1 / 3, 1e-7));
      final q = findPois(
        f: math.sin,
        xMin: -15,
        xMax: 15,
        unitsPerPxX: 0.05,
        centerX: 0,
      ).firstWhere((p) => p.type == PoiType.maximum && p.x > 0 && p.x < 2);
      expect(q.x, closeTo(math.pi / 2, 1e-7));
    });
  });

  group('findPois extrema between grid points', () {
    test('maximum exactly halfway between two grid points', () {
      final found = pois((x) => -(x - 400.5) * (x - 400.5), xMin: 0, xMax: 800);
      final maxima = ofType(found, PoiType.maximum);
      expect(maxima, hasLength(1));
      expect(maxima.single.x, closeTo(400.5, 1e-6));
    });

    test('minimum exactly halfway between two grid points', () {
      final found = pois(
        (x) => (x - 400.5) * (x - 400.5) - 1,
        xMin: 0,
        xMax: 800,
      );
      expect(ofType(found, PoiType.minimum), hasLength(1));
    });
  });

  group('findPois intersections and intercept', () {
    test('x² − 2 with 2x: 1 ± √3', () {
      final found = pois((x) => x * x - 2, others: {'g': (x) => 2 * x});
      final cuts = ofType(found, PoiType.intersection);
      expect(cuts, hasLength(2));
      expect(cuts[0].x, closeTo(1 - math.sqrt(3), 1e-9));
      expect(cuts[1].x, closeTo(1 + math.sqrt(3), 1e-9));
      expect(cuts.every((p) => p.other == 'g'), isTrue);
      // y lies on the curve, not on the x axis.
      expect(cuts[0].y, closeTo(2 * (1 - math.sqrt(3)), 1e-9));
      expect(cuts[1].y, closeTo(2 * (1 + math.sqrt(3)), 1e-9));
    });

    test('parallel lines: no intersection', () {
      final found = pois((x) => x, others: {'g': (x) => x + 1});
      expect(ofType(found, PoiType.intersection), isEmpty);
    });

    test('y-intercept f(0)', () {
      final found = pois((x) => x * x - 2);
      final cuts = ofType(found, PoiType.yIntercept);
      expect(cuts, hasLength(1));
      expect(cuts.single.x, 0);
      expect(cuts.single.y, -2);
    });

    test('no intercept for a gap at 0', () {
      final found = pois((x) => x == 0 ? double.nan : 1 / x);
      expect(ofType(found, PoiType.yIntercept), isEmpty);
    });

    test('no intercept outside the range', () {
      final found = pois((x) => x * x - 2, xMin: 5, xMax: 15);
      expect(ofType(found, PoiType.yIntercept), isEmpty);
    });
  });

  group('findPois functions that vanish or coincide on an interval', () {
    List<Poi> all(CompiledFn f, {Map<String, CompiledFn> others = const {}}) =>
        findPois(
          f: f,
          xMin: -15,
          xMax: 15,
          unitsPerPxX: 0.05,
          centerX: 0,
          others: others,
        );

    test('constant 0: only the intercept, no row of zeros', () {
      final found = all((_) => 0);
      expect(ofType(found, PoiType.zero), isEmpty);
      expect(ofType(found, PoiType.yIntercept), hasLength(1));
    });

    test('|x| − x and floor(x): no zeros on the flat part', () {
      expect(ofType(all((x) => x.abs() - x), PoiType.zero), isEmpty);
      expect(ofType(all((x) => x.floorToDouble()), PoiType.zero), isEmpty);
    });

    test('identical functions: no row of intersections', () {
      final found = all((x) => x * x, others: {'g': (x) => x * x});
      expect(ofType(found, PoiType.intersection), isEmpty);
      final half = all((x) => x.abs(), others: {'g': (x) => x});
      expect(ofType(half, PoiType.intersection), isEmpty);
    });
  });

  group('findPois tangents, edges and double zeros', () {
    List<Poi> at(
      CompiledFn f, {
      double center = 0.0137,
      Map<String, CompiledFn> others = const {},
    }) => findPois(
      f: f,
      xMin: center - 15,
      xMax: center + 15,
      unitsPerPxX: 0.05,
      centerX: center,
      others: others,
    );

    test('x² touches 2x − 1 at 1', () {
      final cuts = ofType(
        at((x) => x * x, others: {'g': (x) => 2 * x - 1}),
        PoiType.intersection,
      );
      expect(cuts, hasLength(1));
      expect(cuts.single.x, closeTo(1, 1e-6));
      expect(cuts.single.y, closeTo(1, 1e-6));
      expect(cuts.single.other, 'g');
    });

    test('sin x touches 1 at π/2 + 2kπ', () {
      final cuts = ofType(
        at(math.sin, others: {'g': (_) => 1}),
        PoiType.intersection,
      );
      expect(cuts.length, greaterThanOrEqualTo(4));
      for (final p in cuts) {
        expect(math.sin(p.x), closeTo(1, 1e-9));
      }
    });

    test('√(x−2): the zero at the edge is found at every pan', () {
      double f(double x) => x >= 2 ? math.sqrt(x - 2) : double.nan;
      for (var k = 0; k < 12; k++) {
        final zeros = ofType(at(f, center: 0.0125 * k), PoiType.zero);
        expect(zeros, hasLength(1), reason: 'pan $k');
        expect(zeros.single.x, 2, reason: 'pan $k');
      }
    });

    test('semicircle √(4−x²): both edge zeros', () {
      double f(double x) => x.abs() <= 2 ? math.sqrt(4 - x * x) : double.nan;
      for (var k = 0; k < 12; k++) {
        final zeros = ofType(at(f, center: 0.0125 * k), PoiType.zero);
        expect(zeros.map((p) => p.x), [-2, 2], reason: 'pan $k');
      }
    });

    test('ln x and 1/√x: no zero at the edge', () {
      double ln(double x) => x > 0 ? math.log(x) : double.nan;
      expect(ofType(at(ln), PoiType.zero).map((p) => p.x), [closeTo(1, 1e-9)]);
      double g(double x) => x > 0 ? 1 / math.sqrt(x) : double.nan;
      expect(ofType(at(g), PoiType.zero), isEmpty);
    });

    test('expanded (x−100)²: the double zero despite cancellation', () {
      final zeros = ofType(
        at((x) => x * x - 200 * x + 10000, center: 100.0137),
        PoiType.zero,
      );
      expect(zeros, hasLength(1));
      expect(zeros.single.x, closeTo(100, 1e-5));
    });

    test('a parabola clearly above the axis has no zero', () {
      expect(ofType(at((x) => x * x + 1e-6), PoiType.zero), isEmpty);
    });
  });

  group('findPois limit', () {
    test('at most 50 POIs, closest to the center', () {
      // sin on [-1000, 1000]: hundreds of zeros/extrema.
      final found = pois(math.sin, xMin: -1000, xMax: 1000);
      expect(found.length, lessThanOrEqualTo(50));
      for (final p in found) {
        expect(p.x.abs(), lessThan(200));
      }
    });

    test('result sorted by x', () {
      final found = pois((x) => x * x - 2, others: {'g': (x) => 2 * x});
      final xs = [for (final p in found) p.x];
      expect(xs, orderedEquals([...xs]..sort()));
    });
  });

  group('Poi JSON', () {
    test('round trip with other', () {
      const poi = Poi(type: PoiType.intersection, x: 1.5, y: 3, other: 'g');
      final back = Poi.fromJson(poi.toJson());
      expect(back, poi);
    });
  });
}
