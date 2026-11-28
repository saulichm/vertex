import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/tokens.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/features/calculator/input_zone.dart';
import 'package:vertex/features/graph/graph_canvas.dart';
import 'package:vertex/graph_render/graph_controller.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

/// Sets the test surface to [size] (logical, dpr 1).
void setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(child: VertexApp()));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

/// Types fractions inside fractions, which makes the input several lines
/// high, and expects every key to stay where it was.
Future<void> expectKeypadKeepsItsPlace(WidgetTester tester) async {
  const ids = ['frac', 'sin', 'd7', 'd0', 'equals'];
  List<Rect> keys() => [
    for (final id in ids) tester.getRect(find.byKey(ValueKey('key:$id'))),
  ];
  final before = keys();
  final input = find.byType(MathEditorView);
  final flat = tester.getSize(input).height;
  for (var depth = 1; depth <= 3; depth++) {
    await tester.tap(find.byKey(const ValueKey('key:frac')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('key:d7')));
    await tester.pump();
    expect(keys(), before, reason: 'fraction depth $depth');
  }
  // The input really got higher, and stays below the history button.
  expect(tester.getSize(input).height, greaterThan(flat + 40));
  expect(
    tester.getRect(input).top,
    greaterThanOrEqualTo(
      tester.getRect(find.textContaining('Show history')).top,
    ),
  );
  expect(tester.takeException(), isNull);
}

void main() {
  group('phone in landscape (5.6)', () {
    testWidgets('calculator: display on the left, deck 5×6 on the right', (
      tester,
    ) async {
      setSurface(tester, const Size(740, 360));
      await pumpApp(tester);
      // Std at the top, Sys at the bottom, visible at the same time.
      expect(find.byKey(const ValueKey('key:sin')), findsOneWidget);
      expect(find.byKey(const ValueKey('key:hex')), findsOneWidget);
      // Open the history, then: history on the left, keypad on the right.
      await tester.tap(find.textContaining('Show history'));
      await tester.pump();
      final history = tester.getRect(find.byType(HistoryStream));
      final keypad = tester.getRect(find.byType(VertexKeypad));
      expect(history.right, lessThanOrEqualTo(keypad.left + 1));
      expect(history.width, moreOrLessEquals(740 * 0.4, epsilon: 8));
    });

    testWidgets('More replaces the bottom deck rows', (tester) async {
      setSurface(tester, const Size(740, 360));
      await pumpApp(tester);
      await tester.tap(find.text('More'));
      await tester.pump();
      // Std still at the top, More at the bottom now instead of Sys.
      expect(find.byKey(const ValueKey('key:sin')), findsOneWidget);
      expect(find.byKey(const ValueKey('key:floor')), findsOneWidget);
      expect(find.byKey(const ValueKey('key:sinh')), findsOneWidget);
      expect(find.byKey(const ValueKey('key:hex')), findsNothing);
      expect(find.byKey(const ValueKey('key:funcf')), findsOneWidget);
    });

    testWidgets('graph: full canvas, list as a sidebar', (tester) async {
      setSurface(tester, const Size(740, 360));
      await pumpApp(tester);
      await tester.tap(find.text('Graph'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(GraphCanvas), findsOneWidget);
      expect(find.byKey(const ValueKey('functionSidebar')), findsOneWidget);
      expect(find.byKey(const ValueKey('graphSheetHandle')), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('functionSidebar'))).width,
        moreOrLessEquals(320),
      );
    });

    testWidgets('sidebar: editing shows the editor with keypad', (
      tester,
    ) async {
      setSurface(tester, const Size(740, 360));
      await pumpApp(tester);
      containerOf(tester)
          .read(workspaceProvider.notifier)
          .defineFunction('f', rowOf('x'));
      await tester.tap(find.text('Graph'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('graphRow:f')));
      await tester.pump();
      // EditPane in the sidebar (editor + full keypad inside).
      expect(find.text('f(x) ='), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('functionSidebar')),
          matching: find.byType(VertexKeypad),
        ),
        findsOneWidget,
      );
    });
  });

  // Current phones are wider than 840 dp in landscape but only around
  // 400 dp high. With two columns, keys 2 dp high remained there.
  group('wide phones in landscape (5.6)', () {
    const phones = <String, (Size, FakeViewPadding)>{
      'iPhone 844×390': (
        Size(844, 390),
        FakeViewPadding(left: 47, right: 47, bottom: 21),
      ),
      'Android 873×393': (Size(873, 393), FakeViewPadding()),
      // System bars as measured in the emulator.
      'Pixel 10 923×411': (
        Size(923, 411),
        FakeViewPadding(left: 54, top: 52, bottom: 24),
      ),
      'iPhone Pro Max 956×440': (
        Size(956, 440),
        FakeViewPadding(left: 62, right: 62, bottom: 21),
      ),
    };
    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('$name: landscape with usable keys', (tester) async {
        setSurface(tester, size);
        tester.view.padding = padding;
        addTearDown(tester.view.resetPadding);
        await pumpApp(tester);
        expect(find.text('Calculator'), findsOneWidget);
        expect(find.byType(GraphCanvas), findsNothing);
        expect(find.byKey(const ValueKey('key:hex')), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const ValueKey('key:d7'))).height,
          greaterThanOrEqualTo(17),
        );
        await tester.tap(find.text('Graph'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(GraphCanvas), findsOneWidget);
        expect(find.byKey(const ValueKey('functionSidebar')), findsOneWidget);
      });
    }

    // Small tablet, foldable: with two columns, text at 1.3× and the
    // history open, no usable digit keys remained.
    for (final size in const [
      Size(1024, 600),
      Size(841, 701),
      Size(1100, 719),
    ]) {
      testWidgets('$size: landscape instead of a column that is too flat', (
        tester,
      ) async {
        setSurface(tester, size);
        await pumpApp(tester);
        expect(find.text('Calculator'), findsOneWidget);
        expect(find.byType(GraphCanvas), findsNothing);
        expect(
          tester.getSize(find.byKey(const ValueKey('key:d7'))).height,
          greaterThanOrEqualTo(40),
        );
      });
    }
  });

  // Small phones: the display reserved its full height, the keys
  // shrank to 38 dp (digits) and 28 dp (functions).
  group('small phone in portrait', () {
    // iPhone SE (2nd/3rd generation): status bar 20 pt, no home indicator.
    const se = Size(375, 667);
    const sePadding = FakeViewPadding(top: 20);

    Future<void> pumpSe(WidgetTester tester, {double textScale = 1}) async {
      setSurface(tester, se);
      tester.view.padding = sePadding;
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(
        ProviderScope(
          child: VertexApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    double keyHeight(WidgetTester tester, String id) =>
        tester.getSize(find.byKey(ValueKey('key:$id'))).height;

    testWidgets('keys reach the minimum tap target', (tester) async {
      await pumpSe(tester);
      expect(keyHeight(tester, 'd7'), greaterThanOrEqualTo(44));
      expect(keyHeight(tester, 'sin'), greaterThanOrEqualTo(33));
      // The display stays above the keypad and keeps its minimum height.
      final keypad = tester.getRect(find.byType(VertexKeypad));
      final toggle = tester.getRect(find.textContaining('Show history'));
      expect(keypad.top - toggle.top, greaterThanOrEqualTo(180));
    });

    testWidgets('key height stays the same when the page changes', (
      tester,
    ) async {
      await pumpSe(tester);
      final before = keyHeight(tester, 'd7');
      await tester.tap(find.text('Bases'));
      // No settle: the caret keeps blinking.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('HEX'), findsWidgets);
      expect(keyHeight(tester, 'd7'), before);
    });

    testWidgets('a tall input does not change the keys', (tester) async {
      await pumpSe(tester);
      await expectKeypadKeepsItsPlace(tester);
    });

    testWidgets('the history sheet does not change the keys', (tester) async {
      await pumpSe(tester);
      final before = keyHeight(tester, 'd7');
      await tester.tap(find.textContaining('Show history'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HistoryStream), findsOneWidget);
      expect(keyHeight(tester, 'd7'), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('system text above 1.3× does not shrink the keys further', (
      tester,
    ) async {
      await pumpSe(tester, textScale: 1.3);
      final limit = keyHeight(tester, 'd7');
      final label = tester.getSize(find.textContaining('Show history'));
      await pumpSe(tester, textScale: 3);
      expect(keyHeight(tester, 'd7'), limit);
      expect(tester.getSize(find.textContaining('Show history')), label);
      expect(limit, greaterThanOrEqualTo(44));
    });
  });

  group('phone in portrait', () {
    for (final size in const [Size(390, 844), Size(412, 915)]) {
      testWidgets('$size: a tall input does not change the keys', (
        tester,
      ) async {
        setSurface(tester, size);
        tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
        addTearDown(tester.view.resetPadding);
        await pumpApp(tester);
        await expectKeypadKeepsItsPlace(tester);
      });
    }
  });

  // The keypad height is derived from the height of the display with a
  // one-line calculation. If that figure were too small, the display
  // would be scaled down; too large, and the gap above it would be more
  // than the headroom.
  group('display baseline', () {
    for (final textScale in const [1.0, 1.3]) {
      testWidgets('text $textScale×: the empty display fills its room', (
        tester,
      ) async {
        setSurface(tester, const Size(390, 800));
        await tester.pumpWidget(
          ProviderScope(
            child: VertexApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final page = tester.getRect(find.byType(CalculatorPage));
        final input = tester.getRect(find.byType(InputZone));
        // Keys between the compact and the ideal height: the display has
        // exactly its baseline height.
        final key = tester.getSize(find.byKey(const ValueKey('key:d7')));
        expect(key.height, inExclusiveRange(52, 63));
        // Not scaled, and below the history row (28 dp), the headroom and
        // its margin (12 dp): the display ends at the keypad, so a wrong
        // baseline would move the input.
        expect(input.height, moreOrLessEquals(InputZone.baselineHeight));
        expect(
          input.top,
          moreOrLessEquals(page.top + 28 + VxTokens.displayHeadroom + 12),
        );
      });
    }
  });

  // Phones without spare height (here the size of a POCO F2 Pro with a
  // navigation bar): a fraction used to shrink the whole display.
  group('fractions fit the display', () {
    Future<void> tap(WidgetTester tester, List<String> ids) async {
      for (final id in ids) {
        await tester.tap(find.byKey(ValueKey('key:$id')));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 600));
    }

    // The keys, and the width of the input zone: a display that was
    // scaled down would be narrower.
    List<Object> below(WidgetTester tester) => [
      tester.getRect(find.byType(InputZone)).width,
      for (final id in ['shift', 'd7', 'equals'])
        tester.getRect(find.byKey(ValueKey('key:$id'))),
    ];

    Future<void> pumpTightPhone(WidgetTester tester) async {
      setSurface(tester, const Size(393, 873));
      tester.view.padding = const FakeViewPadding(top: 35, bottom: 48);
      addTearDown(tester.view.resetPadding);
      await pumpApp(tester);
      // No spare height: the keys are smaller than the width allows.
      final key = tester.getSize(find.byKey(const ValueKey('key:d7')));
      expect(key.height, lessThan(63));
    }

    const inputs = <String, List<String>>{
      'a fraction': ['frac', 'd7', 'right', 'd2'],
      'a fraction of fractions': [
        'frac', 'frac', 'd7', 'right', 'd2', 'right', 'right', //
        'frac', 'd7', 'right', 'd2',
      ],
      'the root of a fraction': ['root', 'frac', 'd7', 'right', 'd2'],
      'a function with a fraction': ['frac', 'd1', 'right', 'x'],
    };
    for (final MapEntry(key: name, value: ids) in inputs.entries) {
      testWidgets('$name moves nothing', (tester) async {
        await pumpTightPhone(tester);
        final before = below(tester);
        await tap(tester, ids);
        expect(
          tester.getSize(find.byType(MathEditorView)).height,
          greaterThan(70),
        );
        expect(below(tester), before, reason: 'typed');
        await tap(tester, ['equals']);
        expect(find.byKey(const ValueKey('currentCalc')), findsOneWidget);
        expect(below(tester), before, reason: 'after =');
        expect(tester.takeException(), isNull);
      });
    }

    // There the conversion needs its room: the input zone grows upwards
    // into the headroom and leaves the rows where they are.
    testWidgets('a fraction on the Bases page moves nothing', (tester) async {
      await pumpTightPhone(tester);
      await tester.tap(find.text('Bases'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final panel = find.byKey(const ValueKey('basePanel'));
      expect(panel, findsOneWidget);
      final before = [tester.getRect(panel), ...below(tester)];
      containerOf(tester)
          .read(calculatorEditorProvider.notifier)
          .replaceInput(
            MathRow([
              FractionNode(numerator: rowOf('7'), denominator: rowOf('2')),
            ]),
          );
      await tester.pump();
      expect(
        tester.getSize(find.byType(MathEditorView)).height,
        greaterThan(70),
      );
      expect([tester.getRect(panel), ...below(tester)], before);
      expect(tester.takeException(), isNull);
    });
  });

  group('tablet (5.7)', () {
    testWidgets('expanded: a tall input does not change the keys', (
      tester,
    ) async {
      setSurface(tester, const Size(1280, 800));
      await pumpApp(tester);
      await expectKeypadKeepsItsPlace(tester);
    });

    testWidgets('medium: keypad max. 560 dp, centered', (tester) async {
      setSurface(tester, const Size(700, 1000));
      await pumpApp(tester);
      // Left edge: (700 − 560) / 2 + 12 padding.
      final left = tester.getTopLeft(find.byKey(const ValueKey('key:d7')));
      expect(left.dx, moreOrLessEquals(82, epsilon: 1));
    });

    testWidgets('expanded: two columns without a segment', (tester) async {
      setSurface(tester, const Size(1280, 800));
      await pumpApp(tester);
      expect(find.byType(CalculatorPage), findsOneWidget);
      expect(find.byType(GraphCanvas), findsOneWidget);
      expect(find.text('Calculator'), findsNothing);
      expect(find.text('Graph'), findsNothing);
      final calcWidth = tester.getSize(find.byType(CalculatorPage)).width;
      expect(calcWidth, inInclusiveRange(420, 480));
    });

    testWidgets('expanded: two columns from 840×720', (tester) async {
      setSurface(tester, const Size(840, 720));
      await pumpApp(tester);
      expect(find.byType(CalculatorPage), findsOneWidget);
      expect(find.byType(GraphCanvas), findsOneWidget);
      expect(find.text('Calculator'), findsNothing);
    });

    testWidgets('expanded: the library opens as a sidebar', (tester) async {
      setSurface(tester, const Size(1280, 800));
      await pumpApp(tester);
      expect(find.byKey(const ValueKey('librarySidebar')), findsNothing);
      await tester.tap(find.text('ƒ'));
      await tester.pump();
      expect(find.byKey(const ValueKey('librarySidebar')), findsOneWidget);
      // The graph stays visible behind it.
      expect(find.byType(GraphCanvas), findsOneWidget);
      await tester.tap(find.text('ƒ'));
      await tester.pump();
      expect(find.byKey(const ValueKey('librarySidebar')), findsNothing);
    });

    testWidgets('expanded: a free x compiles the preview curve', (
      tester,
    ) async {
      setSurface(tester, const Size(1280, 800));
      await pumpApp(tester);
      final container = containerOf(tester);
      expect(container.read(graphPreviewProvider), isNull);
      container
          .read(calculatorEditorProvider.notifier)
          .replaceInput(rowOf('2x+1'));
      await tester.pump();
      final preview = container.read(graphPreviewProvider);
      expect(preview, isNotNull);
      expect(preview!.fn(1), moreOrLessEquals(3));
    });
  });

  group('dashPath', () {
    test('dashes shorter than the original', () {
      final source = Path()
        ..moveTo(0, 0)
        ..lineTo(100, 0);
      final dashed = dashPath(source, 6, 4);
      var solidLen = 0.0;
      for (final m in source.computeMetrics()) {
        solidLen += m.length;
      }
      var dashLen = 0.0;
      for (final m in dashed.computeMetrics()) {
        dashLen += m.length;
      }
      expect(dashLen, greaterThan(0));
      expect(dashLen, lessThan(solidLen));
    });
  });
}
