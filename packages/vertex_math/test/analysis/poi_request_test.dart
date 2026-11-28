import 'dart:convert';
import 'dart:isolate';

import 'package:test/test.dart';
import 'package:vertex_math/src/analysis/isolate_env.dart';
import 'package:vertex_math/vertex_math.dart';

List<Poi> ofType(List<Poi> pois, PoiType type) =>
    pois.where((p) => p.type == type).toList();

void main() {
  group('runPoiAnalysis', () {
    MathRow chars(String s) =>
        MathRow([for (final c in s.split('')) CharNode(c)]);

    PoiRequest requestFor(String target, Map<String, MathRow> bodies) {
      return PoiRequest(
        target: target,
        bodies: {
          for (final e in bodies.entries) e.key: EditorJson.rowToJson(e.value),
        },
        variables: const {},
        angleMode: AngleMode.rad,
        xMin: -10,
        xMax: 10,
        unitsPerPxX: 0.025,
        centerX: 0,
      );
    }

    // x² − 2 as nodes: `x`, superscript `2`, `−`, `2`.
    MathRow xSquaredMinus2() => MathRow([
      const CharNode('x'),
      SupNode(exponent: chars('2')),
      const CharNode('−'),
      const CharNode('2'),
    ]);

    test('analysis via MathRow JSON (x² − 2)', () {
      final req = requestFor('f', {'f': xSquaredMinus2()});
      final found = ofType(runPoiAnalysis(req), PoiType.zero);
      expect(found, hasLength(2));
    });

    test('analysis with intersection (x² − 2 with 2x)', () {
      final req = requestFor('f', {'f': xSquaredMinus2(), 'g': chars('2x')});
      final found = runPoiAnalysis(req);
      final cuts = ofType(found, PoiType.intersection);
      expect(cuts, hasLength(2));
      expect(cuts.every((p) => p.other == 'g'), isTrue);
    });

    test('target calls a hidden function', () {
      final req = PoiRequest(
        target: 'f',
        bodies: {
          'f': EditorJson.rowToJson(
            MathRow([
              FuncNode(
                function: const UserFunctionRef('g'),
                args: [chars('x')],
              ),
            ]),
          ),
          'g': EditorJson.rowToJson(xSquaredMinus2()),
        },
        others: const {},
        variables: const {},
        angleMode: AngleMode.rad,
        xMin: -10,
        xMax: 10,
        unitsPerPxX: 0.025,
        centerX: 0,
      );
      final found = runPoiAnalysis(req);
      expect(ofType(found, PoiType.zero), hasLength(2));
      // g is not in others: no intersections with g.
      expect(ofType(found, PoiType.intersection), isEmpty);
      final viaJson = [
        for (final e in poiAnalysisEntry(req.toJson())) Poi.fromJson(e),
      ];
      expect(viaJson, found);
    });

    test('broken target yields an empty list', () {
      final req = PoiRequest(
        target: 'f',
        bodies: const {
          'f': {'tag': 'row', 'nodes': 'kaputt'},
        },
        variables: const {},
        angleMode: AngleMode.rad,
        xMin: -10,
        xMax: 10,
        unitsPerPxX: 0.025,
        centerX: 0,
      );
      expect(runPoiAnalysis(req), isEmpty);
    });

    test('isolate entry point returns a JSON list', () async {
      final req = requestFor('f', {'f': xSquaredMinus2()});
      final json = await Isolate.run(() => poiAnalysisEntry(req.toJson()));
      final found = ofType([
        for (final e in json) Poi.fromJson(e),
      ], PoiType.zero);
      expect(found, hasLength(2));
    });

    test('an empty or non-finite range yields an empty list', () {
      PoiRequest ranged(double xMin, double xMax) => PoiRequest(
        target: 'f',
        bodies: {'f': EditorJson.rowToJson(xSquaredMinus2())},
        variables: const {},
        angleMode: AngleMode.rad,
        xMin: xMin,
        xMax: xMax,
        unitsPerPxX: 0.025,
        centerX: 0,
      );
      expect(runPoiAnalysis(ranged(-10, 10)), isNotEmpty);
      expect(runPoiAnalysis(ranged(3, 3)), isEmpty);
      expect(runPoiAnalysis(ranged(10, -10)), isEmpty);
      expect(runPoiAnalysis(ranged(double.nan, 10)), isEmpty);
      expect(runPoiAnalysis(ranged(-10, double.infinity)), isEmpty);
    });

    test('request JSON round trip', () {
      final req = PoiRequest(
        target: 'f',
        bodies: {'f': EditorJson.rowToJson(xSquaredMinus2())},
        variables: {'a': EditorJson.valueToJson(RationalValue.fromInt(2))},
        angleMode: AngleMode.deg,
        ans: EditorJson.valueToJson(RealValue(0.5)),
        xMin: -1,
        xMax: 2,
        unitsPerPxX: 0.01,
        centerX: 0.5,
        others: {'g'},
      );
      final back = PoiRequest.fromJson(jsonDecode(jsonEncode(req.toJson())));
      expect(back.toJson(), req.toJson());
    });

    test('a request of the wrong shape yields an empty list', () {
      final valid = requestFor('f', {'f': xSquaredMinus2()}).toJson();
      expect(poiAnalysisEntry(valid), isNotEmpty);
      for (final broken in <Map<String, Object?>>[
        {},
        {...valid, 'target': 7},
        {...valid, 'bodies': 'none'},
        {
          ...valid,
          'bodies': {'f': 'row'},
        },
        {...valid, 'angle': 'grad'},
        {...valid, 'xMin': 'left'},
        {...valid, 'xMax': double.nan},
        {
          ...valid,
          'others': [1, 2],
        },
        {...valid, 'ans': 3},
      ]) {
        expect(poiAnalysisEntry(broken), isEmpty, reason: '$broken');
        expect(
          () => PoiRequest.fromJson(broken),
          throwsFormatException,
          reason: '$broken',
        );
      }
    });
  });

  group('Poi JSON', () {
    test('wrong shapes are format errors', () {
      const poi = Poi(type: PoiType.zero, x: 1, y: 0);
      for (final broken in <Object?>[
        null,
        'poi',
        {...poi.toJson(), 't': 'saddle'},
        {...poi.toJson(), 'x': '1'},
        {...poi.toJson(), 'y': double.infinity},
        {...poi.toJson(), 'o': 3},
      ]) {
        expect(() => Poi.fromJson(broken), throwsFormatException);
      }
    });
  });

  group('guardedAnalysis', () {
    test('returns the result', () {
      expect(guardedAnalysis(0, () => 42), 42);
    });

    test('data of the wrong shape yields the fallback', () {
      expect(guardedAnalysis(0, () => throw const FormatException('shape')), 0);
    });

    test('a defect is not swallowed where assertions are enabled', () {
      expect(
        () => guardedAnalysis<int>(0, () => throw StateError('defect')),
        throwsStateError,
      );
      expect(
        () => guardedAnalysis<int>(0, () => throw ArgumentError('defect')),
        throwsArgumentError,
      );
    });
  });
}
