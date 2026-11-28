import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/graph/graph_summary.dart';
import 'package:vertex/l10n/src/app_localizations_en.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  final en = AppLocalizationsEn();

  List<Poi> x24() => [
    Poi(type: PoiType.zero, x: -math.sqrt2, y: 0),
    Poi(type: PoiType.zero, x: math.sqrt2, y: 0),
    const Poi(type: PoiType.minimum, x: 0, y: -2),
    const Poi(type: PoiType.yIntercept, x: 0, y: -2),
  ];

  group('graphSummary', () {
    test('comma separator', () {
      expect(
        graphSummary(en, [(name: 'f', pois: x24())], separator: ','),
        'f, zeros at −1,414 and 1,414, minimum at 0, −2, '
        'y-intercept at −2',
      );
    });

    test('concept example', () {
      expect(
        graphSummary(en, [(name: 'f', pois: x24())], separator: '.'),
        'f, zeros at −1.414 and 1.414, minimum at 0, −2, '
        'y-intercept at −2',
      );
    });

    test('singular, maximum, intersections', () {
      expect(
        graphSummary(en, [
          (
            name: 'f',
            pois: [
              const Poi(type: PoiType.zero, x: 1, y: 0),
              const Poi(type: PoiType.maximum, x: 0, y: 1),
              const Poi(type: PoiType.intersection, x: 2, y: 2, other: 'g'),
              const Poi(type: PoiType.intersection, x: -1, y: -1, other: 'g'),
              const Poi(type: PoiType.intersection, x: 0, y: 0, other: 'h'),
            ],
          ),
        ], separator: ','),
        'f, zero at 1, maximum at 0, 1, '
        'intersections with g at 2 and −1, intersection with h at 0',
      );
    });

    test('without POIs only names, empty graph', () {
      expect(
        graphSummary(en, [
          (name: 'f', pois: []),
          (name: 'g', pois: []),
        ], separator: ','),
        'f; g',
      );
      expect(graphSummary(en, [], separator: ','), 'No functions');
    });
  });
}
