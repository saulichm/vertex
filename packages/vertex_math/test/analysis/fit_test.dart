import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  group('autoFitRanges', () {
    test('x² − 2: POIs visible with margin', () {
      final r = autoFitRanges(fns: {'f': (x) => x * x - 2});
      // POIs: ±√2, minimum (0, −2), intercept (0, −2).
      expect(r.xMin, lessThan(-math.sqrt2));
      expect(r.xMax, greaterThan(math.sqrt2));
      // 20 % margin around [−√2, √2]: span 2.828 + 2·0.566.
      expect(r.xMax - r.xMin, closeTo(2 * math.sqrt2 * 1.4, 1e-9));
      expect(r.yMin, lessThan(-2));
      expect(r.yMax, greaterThan(0));
    });

    test('constant function: ±5 around the value', () {
      final r = autoFitRanges(fns: {'f': (_) => 3});
      expect(r.yMin, closeTo(-2, 1e-9));
      expect(r.yMax, closeTo(8, 1e-9));
      // x: only the intercept (0, 3) → ±5 around 0.
      expect(r.xMin, closeTo(-5, 1e-9));
      expect(r.xMax, closeTo(5, 1e-9));
    });

    test('distant POIs via expansion', () {
      // Minimum at x = 50: [−10, 10] empty, [−100, 100] hits.
      final r = autoFitRanges(fns: {'f': (x) => (x - 50) * (x - 50)});
      expect(r.xMin, lessThan(50));
      expect(r.xMax, greaterThan(50));
    });

    test('without POIs: [−10, 10]', () {
      // Completely undefined (concept 8.6): no POIs, no samples.
      final r = autoFitRanges(fns: {'f': (_) => double.nan});
      expect(r.xMin, -10);
      expect(r.xMax, 10);
      expect(r.yMin, -10);
      expect(r.yMax, 10);
    });

    test('xOverride fixes x (mini graph)', () {
      final r = autoFitRanges(
        fns: {'f': (x) => (x - 50) * (x - 50)},
        xOverride: (-10, 10),
      );
      expect(r.xMin, -10);
      expect(r.xMax, 10);
      // y from samples over [−10, 10]: f(−10) = 3600 … f(10) = 1600.
      expect(r.yMin, greaterThan(1000));
    });

    test('span: search and fallback in ±span (DEG default)', () {
      final r = autoFitRanges(fns: {'f': (_) => double.nan}, span: 360);
      expect((r.xMin, r.xMax), (-360, 360));
      expect(
        defaultSpanFor(angleMode: AngleMode.deg, usesAngles: true),
        autoFitDegreeSpan,
      );
      expect(
        defaultSpanFor(angleMode: AngleMode.rad, usesAngles: true),
        autoFitDefaultSpan,
      );
      expect(
        defaultSpanFor(angleMode: AngleMode.deg, usesAngles: false),
        autoFitDefaultSpan,
      );
    });

    test('empty functions: [−10, 10]²', () {
      final r = autoFitRanges(fns: {});
      expect((r.xMin, r.xMax, r.yMin, r.yMax), (-10, 10, -10, 10));
    });
  });

  group('autoFitRanges for common shapes', () {
    // The fit must show the curve: a sane x window around the origin and
    // a y window that contains f at several places of that window.
    void expectUsable(
      double Function(double) f, {
      double maxHalfX = 20,
      double minSpanX = 1,
    }) {
      final r = autoFitRanges(fns: {'f': f});
      expect(r.xMax - r.xMin, greaterThanOrEqualTo(minSpanX));
      expect(r.xMin, greaterThanOrEqualTo(-maxHalfX));
      expect(r.xMax, lessThanOrEqualTo(maxHalfX));
      expect((r.yMax - r.yMin).isFinite, isTrue);
      expect(r.yMax - r.yMin, lessThan(1e6));
      var visible = 0;
      for (var i = 0; i <= 100; i++) {
        final y = f(r.xMin + (r.xMax - r.xMin) * i / 100);
        if (y.isFinite && y >= r.yMin && y <= r.yMax) visible++;
      }
      expect(visible, greaterThan(40));
    }

    test('e^x: no fit to the underflow zeros far left', () {
      expectUsable(math.exp);
    });

    test('e^(−x)', () {
      expectUsable((x) => math.exp(-x));
    });

    test('e^(−x²): the bell stays in view', () {
      expectUsable((x) => math.exp(-x * x));
      final r = autoFitRanges(fns: {'f': (x) => math.exp(-x * x)});
      expect(r.yMax, greaterThan(0.5));
    });

    test('cosh: no zoom onto the inexact minimum next to the intercept', () {
      expectUsable((x) => (math.exp(x) + math.exp(-x)) / 2);
    });

    test('1/(1+x²)', () {
      expectUsable((x) => 1 / (1 + x * x));
    });

    test('ln x: the zero found first is not lost by the expansion', () {
      final r = autoFitRanges(
        fns: {'f': (x) => x > 0 ? math.log(x) : double.nan},
      );
      expect(r.xMin, closeTo(-4, 1e-6));
      expect(r.xMax, closeTo(6, 1e-6));
    });

    test('overflowing y range falls back to finite bounds', () {
      final r = autoFitRanges(fns: {'f': (x) => 1e308 * x});
      expect(r.yMin.isFinite && r.yMax.isFinite, isTrue);
      expect(r.yMin, lessThan(r.yMax));
    });
  });

  group('runAutoFit', () {
    MathRow chars(String s) =>
        MathRow([for (final c in s.split('')) CharNode(c)]);

    test('analysis via MathRow JSON', () {
      final req = FitRequest(
        bodies: {
          'f': EditorJson.rowToJson(
            MathRow([
              const CharNode('x'),
              SupNode(exponent: chars('2')),
              const CharNode('−'),
              const CharNode('2'),
            ]),
          ),
        },
        variables: const {},
        angleMode: AngleMode.rad,
      );
      final r = runAutoFit(req);
      expect(r.xMin, lessThan(-math.sqrt2));
      expect(r.xMax, greaterThan(math.sqrt2));
    });

    test('isolate entry point returns a JSON range', () async {
      final req = FitRequest(
        bodies: {'f': EditorJson.rowToJson(chars('3'))},
        variables: const {},
        angleMode: AngleMode.rad,
      );
      final json = await Isolate.run(() => autoFitEntry(req.toJson()));
      expect(json['yMin'], closeTo(-2, 1e-9));
      expect(json['yMax'], closeTo(8, 1e-9));
    });

    test('DEG + trigonometric function: search in degrees (±360)', () {
      final sinX = MathRow([
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
      ]);
      FitRequest request(AngleMode mode) => FitRequest(
        bodies: {'f': EditorJson.rowToJson(sinX)},
        variables: const {},
        angleMode: mode,
      );
      final deg = runAutoFit(request(AngleMode.deg));
      // Zeros/extrema at multiples of 90° up to ±360° plus margin.
      expect(deg.xMin, lessThanOrEqualTo(-360));
      expect(deg.xMax, greaterThanOrEqualTo(360));
      expect(deg.xMax, lessThan(1000));
      expect(deg.yMin, lessThan(-0.9));
      expect(deg.yMax, greaterThan(0.9));
      // RAD stays at the default ([−10, 10] with POIs up to ±3π).
      final rad = runAutoFit(request(AngleMode.rad));
      expect(rad.xMax, lessThan(15));
    });

    test('DEG: trigonometric function through a called user function', () {
      final req = FitRequest(
        bodies: {
          'f': EditorJson.rowToJson(
            MathRow([
              FuncNode(function: const BuiltinRef('cos'), args: [chars('x')]),
            ]),
          ),
          'g': EditorJson.rowToJson(
            MathRow([
              const CharNode('2'),
              FuncNode(
                function: const UserFunctionRef('f'),
                args: [chars('x')],
              ),
            ]),
          ),
        },
        targets: const {'g'},
        variables: const {},
        angleMode: AngleMode.deg,
      );
      final r = runAutoFit(req);
      expect(r.xMax, greaterThanOrEqualTo(360));
    });

    test('request JSON round trip', () {
      final req = FitRequest(
        bodies: {'f': EditorJson.rowToJson(chars('x'))},
        variables: {'a': EditorJson.valueToJson(RationalValue.fromInt(2))},
        angleMode: AngleMode.deg,
        ans: EditorJson.valueToJson(RealValue(0.5)),
        xMin: -3,
        xMax: 4,
        targets: {'f'},
      );
      final back = FitRequest.fromJson(jsonDecode(jsonEncode(req.toJson())));
      expect(back.toJson(), req.toJson());
    });

    test('a request of the wrong shape yields the default', () {
      final valid = FitRequest(
        bodies: {'f': EditorJson.rowToJson(chars('x'))},
        variables: const {},
        angleMode: AngleMode.rad,
        xMin: -3,
        xMax: 4,
      ).toJson();
      expect(autoFitEntry(valid)['xMin'], -3);
      for (final broken in <Map<String, Object?>>[
        {},
        {...valid, 'bodies': 'none'},
        {
          ...valid,
          'variables': [1],
        },
        {...valid, 'angle': 'grad'},
        {...valid, 'xMin': 'left'},
        {...valid, 'targets': 'f'},
      ]) {
        expect(autoFitEntry(broken), {
          'xMin': -10.0,
          'xMax': 10.0,
          'yMin': -10.0,
          'yMax': 10.0,
        }, reason: '$broken');
        expect(() => FitRequest.fromJson(broken), throwsFormatException);
      }
    });

    test('broken request yields the default', () {
      final r = runAutoFit(
        FitRequest(
          bodies: const {
            'f': {'tag': 'row', 'nodes': 'kaputt'},
          },
          variables: const {},
          angleMode: AngleMode.rad,
        ),
      );
      expect((r.xMin, r.xMax, r.yMin, r.yMax), (-10, 10, -10, 10));
    });
  });
}
