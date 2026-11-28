import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/graph/point_card.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

Future<void> pumpCard(
  WidgetTester tester,
  PointCardModel model, {
  Locale? locale,
}) async {
  await pumpVx(
    tester,
    SizedBox(
      width: 800,
      height: 600,
      child: PointCard(
        anchor: const Offset(400, 300),
        canvasSize: const Size(800, 600),
        model: model,
      ),
    ),
    locale: locale,
  );
}

void main() {
  group('pointCardModel', () {
    test('6 significant digits with separator', () {
      final m = pointCardModel(
        title: 'f',
        x: 1.4142135623730951,
        y: -2,
        undefinedText: (x) => 'ndef $x',
        separator: ',',
      );
      expect(m.xDisplay, '1,41421');
      expect(m.yDisplay, '−2');
      expect(m.defined, isTrue);
    });

    test('trace x: short decimal within one pixel', () {
      // 0.025 units per pixel → step 0.01.
      expect(traceDisplayX(1.41421356, 0.025), 1.41);
      expect(traceDisplayX(0.1 + 0.2, 0.05), 0.3);
      expect(traceDisplayX(-3.5e-8, 0.64), 0);
      expect(traceDisplayX(-3.5e-8, 0.64).isNegative, isFalse);
      // Units ≥ 1: whole multiples of a power of ten.
      expect(traceDisplayX(1234.4, 30), 1230);
      // Far from the origin at maximum zoom: no int overflow.
      expect(traceDisplayX(1e7, 1e-12), 1e7);
      // Never further than one pixel away.
      for (final u in [0.05, 0.013, 3.0, 2e-7]) {
        for (final x in [1.2345678, -77.123456, 0.000123456]) {
          expect((traceDisplayX(x, u) - x).abs(), lessThanOrEqualTo(u));
        }
      }
    });

    test('the card shows, copies and inserts one pair', () {
      const units = 0.025;
      double f(double x) => x * x;
      final x = traceDisplayX(1.41421356, units);
      final m = pointCardModel(
        title: 'f',
        x: x,
        y: f(x),
        undefinedText: (x) => 'ndef $x',
        separator: '.',
        xStep: units,
      );
      expect(m.xDisplay, '1.41');
      expect(m.yDisplay, '1.9881');
      expect(m.insertX, 1.41);
      expect(m.insertY, f(1.41));
      expect(m.copyText, '(1.41 \u2502 ${f(1.41)})');
    });

    test('far from the origin neighbouring trace positions differ', () {
      String shown(double x) => pointCardModel(
        title: 'f',
        x: x,
        y: 0,
        undefinedText: (x) => 'ndef $x',
        separator: '.',
        xStep: 1e-7,
      ).xDisplay;
      expect(shown(1000.0000004), isNot(shown(1000.0000007)));
    });

    test('rounding residue far below a pixel shows 0', () {
      // sin(x) in degrees right next to the origin.
      final m = pointCardModel(
        title: 'f',
        x: traceDisplayX(-3.5e-8, 0.64),
        y: -6.19867e-10,
        undefinedText: (x) => 'ndef $x',
        separator: '.',
        xStep: 0.64,
        pixelUnitsY: 0.005,
      );
      expect(m.xDisplay, '0');
      expect(m.yDisplay, '0');
      expect(m.insertY, 0);
      expect(m.copyText, endsWith('\u2502 0)'));
    });

    test('small values stay when the zoom resolves them', () {
      final m = pointCardModel(
        title: 'f',
        x: 0,
        y: -6.19867e-10,
        undefinedText: (x) => 'ndef $x',
        separator: '.',
        pixelUnitsY: 1e-11,
      );
      expect(m.yDisplay, isNot('0'));
      expect(m.insertY, -6.19867e-10);
    });

    test('a POI does not round x', () {
      final m = pointCardModel(
        title: 'Zero',
        x: 1.41421356,
        y: 0,
        undefinedText: (x) => 'ndef $x',
        separator: '.',
      );
      expect(m.xDisplay, '1.41421');
    });

    test('undefined: text instead of coordinates, no actions', () {
      final m = pointCardModel(
        title: 'f',
        x: 0,
        y: double.nan,
        undefinedText: (x) => 'Not defined at x = $x',
        separator: ',',
      );
      expect(m.defined, isFalse);
      expect(m.undefinedText, 'Not defined at x = 0');
      expect(m.copyText, isEmpty);
      expect(m.insertY, isNull);
    });

    test('copy text uses full doubles', () {
      final m = pointCardModel(
        title: 'Zero',
        x: 1.4142135623730951,
        y: 0,
        undefinedText: (x) => 'ndef $x',
        separator: ',',
      );
      expect(m.copyText, '(1,4142135623730951 │ 0)');
    });
  });

  group('poiTitle', () {
    test('types', () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      expect(poiTitle(en, const Poi(type: PoiType.zero, x: 1, y: 0)), 'Zero');
      expect(
        poiTitle(en, const Poi(type: PoiType.minimum, x: 0, y: 0)),
        'Minimum',
      );
      expect(
        poiTitle(en, const Poi(type: PoiType.maximum, x: 0, y: 0)),
        'Maximum',
      );
      expect(
        poiTitle(
          en,
          const Poi(type: PoiType.intersection, x: 1, y: 2, other: 'g'),
        ),
        'Intersection with g',
      );
      expect(
        poiTitle(en, const Poi(type: PoiType.yIntercept, x: 0, y: -2)),
        'y-intercept',
      );
    });
  });

  group('PointCard', () {
    PointCardModel model() => pointCardModel(
      title: 'Zero',
      x: 1.4142135623730951,
      y: 0,
      undefinedText: (x) => 'not defined at x = $x',
      separator: '.',
    );

    // On the phone, the card of a point at the top right lay under
    // "Reset view" and the menu.
    for (final (name, canvas, anchor) in const [
      ('moves left', Size(393, 400), Offset(330, 150)),
      (
        'moves down when there is no room on the left',
        Size(340, 400),
        Offset(290, 150),
      ),
    ]) {
      testWidgets('buttons at the top right: $name', (tester) async {
        const controls = Size(100, 56);
        final blocked = Rect.fromLTRB(
          canvas.width - controls.width,
          0,
          canvas.width,
          controls.height,
        );
        Future<Rect> cardRect(Size controlsSize) async {
          await pumpVx(
            tester,
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: canvas,
                // As in the canvas: loose constraints from a Stack.
                child: Stack(
                  children: [
                    PointCard(
                      anchor: anchor,
                      canvasSize: canvas,
                      controlsSize: controlsSize,
                      model: pointCardModel(
                        title: 'Intersection with g',
                        x: 2.30278,
                        y: 3.30278,
                        undefinedText: (x) => 'ndef $x',
                        separator: '.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          return tester.getRect(find.byType(IntrinsicWidth));
        }

        // Control: without the size the card would lie under the buttons.
        final plain = await cardRect(Size.zero);
        expect(plain.overlaps(blocked), isTrue, reason: '$plain');
        final card = await cardRect(controls);
        expect(card.overlaps(blocked), isFalse, reason: '$card');
        expect(card.left, greaterThanOrEqualTo(8));
        expect(card.right, lessThanOrEqualTo(canvas.width));
      });
    }

    testWidgets('prefers a side that covers no other point', (tester) async {
      const canvas = Size(393, 600);
      const anchor = Offset(200, 300);
      Future<Rect> cardRect(List<Offset> avoid) async {
        await pumpVx(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: canvas,
              child: Stack(
                children: [
                  PointCard(
                    anchor: anchor,
                    canvasSize: canvas,
                    avoid: avoid,
                    model: model(),
                  ),
                ],
              ),
            ),
          ),
        );
        return tester.getRect(find.byType(IntrinsicWidth));
      }

      // Default: above the point.
      final plain = await cardRect(const []);
      expect(plain.bottom, lessThan(anchor.dy));
      // A neighbour right above the point: the card goes elsewhere.
      const neighbour = Offset(200, 250);
      expect(plain.contains(neighbour), isTrue);
      final moved = await cardRect(const [neighbour]);
      expect(moved.contains(neighbour), isFalse);
      expect(moved.contains(anchor), isFalse);
      // Neighbours on all sides: the least covering side, still on canvas.
      final crowded = await cardRect(const [
        Offset(200, 250),
        Offset(200, 350),
        Offset(260, 300),
      ]);
      expect(crowded.contains(anchor), isFalse);
      expect(crowded.left, greaterThanOrEqualTo(8));
      expect(crowded.right, lessThanOrEqualTo(canvas.width));
    });

    testWidgets('card buttons have 44 dp hit areas, 36 dp looks', (
      tester,
    ) async {
      await pumpCard(tester, model());
      final copy = find.byKey(const ValueKey('pointCard:copy'));
      expect(tester.getSize(copy), const Size(44, 44));
      final insert = find.byKey(const ValueKey('pointCard:insert'));
      // The visible buttons keep their 8 dp gap.
      expect(
        tester.getRect(insert).left - tester.getRect(copy).right,
        moreOrLessEquals(0),
      );
    });

    testWidgets('shows title, coordinates and actions', (tester) async {
      await pumpCard(tester, model());
      expect(find.text('Zero'), findsOneWidget);
      expect(find.text('(1.41421 │ 0)'), findsOneWidget);
      expect(find.byKey(const ValueKey('pointCard:copy')), findsOneWidget);
      expect(find.byKey(const ValueKey('pointCard:insert')), findsOneWidget);
    });

    testWidgets('undefined hides the actions', (tester) async {
      await pumpCard(
        tester,
        pointCardModel(
          title: 'f',
          x: 0,
          y: double.nan,
          undefinedText: (x) => 'not defined at x = $x',
          separator: '.',
        ),
      );
      expect(find.text('not defined at x = 0'), findsOneWidget);
      expect(find.byKey(const ValueKey('pointCard:copy')), findsNothing);
      expect(find.byKey(const ValueKey('pointCard:insert')), findsNothing);
      // Another x can still be entered.
      expect(find.byKey(const ValueKey('pointCard:enter')), findsOneWidget);
    });

    testWidgets('copy writes the clipboard + toast', (tester) async {
      // flutter_tester does not answer clipboard calls: install a mock
      // (otherwise the test hangs forever in the channel await).
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboard = (call.arguments as Map)['text'] as String?;
              return null;
            }
            if (call.method == 'Clipboard.getData') {
              return {'text': clipboard};
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await pumpCard(tester, model());
      await tester.tap(find.byKey(const ValueKey('pointCard:copy')));
      await tester.pump();
      expect(clipboard, '(1.4142135623730951 │ 0)');
      expect(find.text('Copied'), findsOneWidget);
    });

    testWidgets('insert creates a chip and switches to the calculator', (
      tester,
    ) async {
      await pumpCard(tester, model());
      final container = containerOf(tester);
      container.read(activeAreaProvider.notifier).showGraph();
      await tester.tap(find.byKey(const ValueKey('pointCard:insert')));
      await tester.pump();
      expect(container.read(activeAreaProvider), AppArea.calculator);
      final root = container.read(calculatorEditorProvider).root;
      final chips = [
        for (final n in root.nodes)
          if (n is ValueChipNode) n,
      ];
      expect(chips, hasLength(1));
      expect(chips.single.value, RealValue(1.4142135623730951));
    });

    testWidgets('long press offers x or y', (tester) async {
      await pumpCard(tester, model());
      final container = containerOf(tester);
      await tester.longPress(find.byKey(const ValueKey('pointCard:insert')));
      await tester.pumpAndSettle();
      expect(find.text('Insert x value'), findsOneWidget);
      expect(find.text('Insert y value'), findsOneWidget);
      await tester.tap(find.text('Insert y value'));
      await tester.pumpAndSettle();
      final root = container.read(calculatorEditorProvider).root;
      final chips = [
        for (final n in root.nodes)
          if (n is ValueChipNode) n,
      ];
      expect(chips.single.value, RealValue(0));
    });

    testWidgets('card swallows taps (canvas stays quiet)', (tester) async {
      // The card is opaque: a tap on the card text triggers nothing
      // (no error, no navigation).
      await pumpCard(tester, model());
      await tester.tap(find.text('(1.41421 │ 0)'));
      await tester.pump();
      expect(find.text('Zero'), findsOneWidget);
    });
  });
}
