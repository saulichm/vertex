import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/graph/point_card.dart';
import 'package:vertex/features/graph/point_sheet.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/model/viewport.dart';
import 'package:vertex/state/analysis.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/numeric_fields.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

MathRow rowOf(String chars) =>
    MathRow([for (final c in chars.split('')) CharNode(c)]);

/// Graph page with f(x) = x² and the trace at x = 1.
Future<ProviderContainer> pumpTraced(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      // No isolate analysis in the FakeAsync test zone.
      overrides: [poiProvider.overrideWithValue(const AsyncValue.data([]))],
      child: const VertexApp(locale: Locale('en')),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text('Graph').first);
  await tester.pump(const Duration(milliseconds: 300));
  final container = containerOf(tester);
  container
      .read(workspaceProvider.notifier)
      .defineFunction(
        'f',
        MathRow([const CharNode('x'), SupNode(exponent: rowOf('2'))]),
      );
  await tester.pump();
  container.read(graphSelectionProvider.notifier).select('f', 1);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return container;
}

void main() {
  final enter = find.byKey(const ValueKey('pointCard:enter'));

  /// A key of the numeric keypad in the sheet (the calculator keypad
  /// stays in the tree behind it).
  Finder key(String id) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is VertexKeypad && w.variant == KeypadVariant.numeric,
    ),
    matching: find.byKey(ValueKey('key:$id')),
  );

  Future<void> press(WidgetTester tester, List<String> ids) async {
    for (final id in ids) {
      await tester.tap(key(id));
      await tester.pump();
    }
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(key('equals'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  String cardText(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(PointCard),
          matching: find.byType(Text),
        ),
      )
      .map((t) => t.data)
      .join(' ');

  group('xForY', () {
    double square(double x) => x * x;

    double? solve(CompiledFn f, double y, double near) =>
        xForY(f: f, y: y, near: near, xMin: -10, xMax: 10, unitsPerPxX: 0.05);

    test('the solution nearest to the current point', () {
      expect(solve(square, 4, 1.5), closeTo(2, 1e-9));
      expect(solve(square, 4, -0.5), closeTo(-2, 1e-9));
    });

    test('a value the curve only touches', () {
      expect(solve(square, 0, 3), closeTo(0, 1e-6));
      expect(
        solve((x) => (x - 1 / 3) * (x - 1 / 3) + 1, 1, 3),
        closeTo(1 / 3, 1e-6),
      );
    });

    test('a value just outside the visible range', () {
      expect(solve(square, 400, 1), closeTo(20, 1e-6));
      expect(solve(square, 400, -1), closeTo(-20, 1e-6));
    });

    test('a value the curve does not reach', () {
      expect(solve(square, -1, 1), isNull);
      expect(solve(square, double.nan, 1), isNull);
    });
  });

  group('point fields', () {
    PointFieldsNotifier fields(ProviderContainer c) =>
        c.read(pointFieldsProvider.notifier);

    test('the first digit replaces the value, the other field empties', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      fields(c)
        ..reset(['1.5', '2.25'])
        ..handleAction(const InsertCharAction('3'));
      expect(c.read(pointFieldsProvider).fields, ['3', '']);
      fields(c).handleAction(const InsertCharAction('1'));
      expect(c.read(pointFieldsProvider).fields, ['31', '']);
    });

    test('the same digit over the old value is a change', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      fields(c)
        ..reset(['3', '9'])
        ..handleAction(const InsertCharAction('3'));
      expect(c.read(pointFieldsProvider).fields, ['3', '']);
    });

    test('the sign key and ⌫ change the value instead', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      fields(c)
        ..reset(['1.5', '2.25'])
        ..handleAction(const InsertCharAction('−'));
      expect(c.read(pointFieldsProvider).fields, ['-1.5', '']);
      fields(c).handleAction(const BackspaceAction());
      expect(c.read(pointFieldsProvider).fields, ['-1.', '']);
    });

    test('typing into the second field empties the first', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      fields(c)
        ..reset(['1.5', '2.25'])
        ..setActive(1)
        ..handleAction(const InsertCharAction('4'));
      expect(c.read(pointFieldsProvider).fields, ['', '4']);
    });
  });

  group('point sheet', () {
    testWidgets('the card offers to enter coordinates', (tester) async {
      await pumpTraced(tester);
      expect(cardText(tester), contains('(1 │ 1)'));
      await openSheet(tester);
      expect(find.text('Point on f'), findsOneWidget);
      final container = containerOf(tester);
      expect(container.read(pointFieldsProvider).fields, ['1', '1']);
      expect(container.read(pointFieldsProvider).active, 0);
    });

    testWidgets('an entered x moves the point there', (tester) async {
      final container = await pumpTraced(tester);
      await openSheet(tester);
      await press(tester, ['d2', 'separator', 'd5']);
      await confirm(tester);
      expect(find.text('Point on f'), findsNothing);
      final selection = container.read(graphSelectionProvider);
      expect(selection.traceX, 2.5);
      expect(selection.traceDigits, isNotNull);
      expect(cardText(tester), contains('(2.5 │ 6.25)'));
    });

    testWidgets('an entered x is shown as typed, not rounded to a pixel', (
      tester,
    ) async {
      final container = await pumpTraced(tester);
      await openSheet(tester);
      await press(tester, [
        'd1',
        'separator',
        'd2',
        'd3',
        'd4',
        'd5',
        'd6',
        'd7',
        'd8',
      ]);
      await confirm(tester);
      expect(container.read(graphSelectionProvider).traceX, 1.2345678);
      expect(cardText(tester), contains('(1.2345678 │'));
    });

    testWidgets('an entered y finds the x nearest to the point', (
      tester,
    ) async {
      final container = await pumpTraced(tester);
      await openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('pointField:y')));
      await tester.pump();
      await press(tester, ['d4']);
      expect(container.read(pointFieldsProvider).fields, ['', '4']);
      await confirm(tester);
      expect(container.read(graphSelectionProvider).traceX, closeTo(2, 1e-9));
      expect(cardText(tester), contains('(2 │ 4)'));
    });

    testWidgets('a y the curve does not reach is refused', (tester) async {
      final container = await pumpTraced(tester);
      await openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('pointField:y')));
      await tester.pump();
      await press(tester, ['d5', 'minus']);
      expect(container.read(pointFieldsProvider).fields, ['', '-5']);
      await confirm(tester);
      expect(find.text('Point on f'), findsOneWidget);
      expect(
        find.text('The curve does not reach this y near the visible range.'),
        findsOneWidget,
      );
      expect(container.read(graphSelectionProvider).traceX, 1);
    });

    testWidgets('an empty field is refused', (tester) async {
      await pumpTraced(tester);
      await openSheet(tester);
      await press(tester, ['clear']);
      await confirm(tester);
      expect(find.text('Enter a number.'), findsOneWidget);
    });

    testWidgets('a point outside the view is brought into it', (tester) async {
      final container = await pumpTraced(tester);
      await openSheet(tester);
      await press(tester, ['d5', 'd0']);
      await confirm(tester);
      expect(container.read(graphSelectionProvider).traceX, 50);
      final viewport = container.read(graphViewportProvider)!;
      final bounds = visibleRange(
        viewport,
        container.read(graphCanvasSizeProvider),
        obscuredBottom: container.read(graphObscuredBottomProvider),
      );
      expect(50, inInclusiveRange(bounds.xMin, bounds.xMax));
      expect(2500, inInclusiveRange(bounds.yMin, bounds.yMax));
      // The zoom stays.
      expect(
        viewport.unitsPerPxX,
        container.read(graphStandardViewportProvider).unitsPerPxX,
      );
    });

    testWidgets('a traced position after that is rounded again', (
      tester,
    ) async {
      final container = await pumpTraced(tester);
      await openSheet(tester);
      await press(tester, ['d2']);
      await confirm(tester);
      expect(container.read(graphSelectionProvider).traceDigits, isNotNull);
      container.read(graphSelectionProvider.notifier).setTrace(1.5);
      expect(container.read(graphSelectionProvider).traceDigits, isNull);
    });
  });
}
