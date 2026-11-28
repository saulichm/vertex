import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

void main() {
  Future<void> pumpHistory(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: VertexApp(
          locale: const Locale('en'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    final history = containerOf(tester).read(historyProvider.notifier);
    for (var n = 1; n <= 20; n++) {
      history.addEntry(
        kind: HistoryKind.calculation,
        input: (fromLinear('$n+1') as Ok<MathRow, MathError>).value,
        result: RationalValue.fromInt(n + 1),
        angleMode: AngleMode.deg,
      );
    }
    await tester.pump();
  }

  Future<void> showHistory(WidgetTester tester) async {
    await tester.tap(find.textContaining('Show history'));
    for (var n = 0; n < 5; n++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // A sheet everywhere except on the phone in landscape, where the
  // history is beside the keypad.
  for (final (name, size, scale, minVisible, sheet) in [
    ('Smartphone', const Size(390, 844), 1.0, 8, true),
    ('small phone, large text', const Size(375, 667), 1.3, 5, true),
    ('landscape, large text', const Size(667, 375), 1.3, 2, false),
    ('Tablet', const Size(820, 1180), 1.0, 8, true),
    ('expanded, large text', const Size(1400, 900), 1.3, 6, true),
  ]) {
    testWidgets('history shows several complete calculations: $name', (
      tester,
    ) async {
      await pumpHistory(tester, size: size, textScale: scale);
      await showHistory(tester);
      expect(find.text('History'), sheet ? findsOneWidget : findsNothing);
      final viewport = tester.getRect(find.byType(HistoryStream));
      final cards = find.descendant(
        of: find.byType(HistoryStream),
        matching: find.byType(HistoryEntryCard),
      );
      final visible =
          [
            for (final element in cards.evaluate())
              tester.getRect(find.byElementPredicate((e) => e == element)),
          ].where(
            (rect) =>
                rect.top >= viewport.top - 0.01 &&
                rect.bottom <= viewport.bottom + 0.01,
          );
      expect(visible.length, greaterThanOrEqualTo(minVisible));
      // The newest entry is in view.
      expect(find.text('= 21').hitTestable(), findsOneWidget);
      // Beside the keypad the keys stay usable; a sheet covers them.
      expect(
        find.byKey(const ValueKey('key:d7')).hitTestable(),
        sheet ? findsNothing : findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the sheet lists the newest calculation first', (tester) async {
    await pumpHistory(tester);
    await showHistory(tester);
    final newest = tester.getRect(find.text('= 21'));
    final older = tester.getRect(find.text('= 20'));
    expect(newest.bottom, lessThanOrEqualTo(older.top));
    final stream = tester.getRect(find.byType(HistoryStream));
    expect(newest.top - stream.top, lessThan(40));
    // The oldest is further down, out of view.
    expect(find.text('= 2'), findsNothing);
  });

  testWidgets('beside the keypad the newest calculation is at the bottom', (
    tester,
  ) async {
    await pumpHistory(tester, size: const Size(740, 360));
    await showHistory(tester);
    expect(find.text('History'), findsNothing);
    final newest = tester.getRect(find.text('= 21'));
    final older = tester.getRect(find.text('= 20'));
    expect(older.bottom, lessThanOrEqualTo(newest.top));
  });

  testWidgets(
    'scroll, load a calculation: the sheet closes and the keys calculate',
    (tester) async {
      await pumpHistory(tester);
      await showHistory(tester);
      final list = find.descendant(
        of: find.byType(HistoryStream),
        matching: find.byType(Scrollable),
      );
      // The oldest entry is at the end of the sheet. The length of a
      // lazily built list settles while scrolling, hence the repeats.
      final position = tester.state<ScrollableState>(list).position;
      expect(position.pixels, 0);
      for (var i = 0; i < 4; i++) {
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
      }
      final first = containerOf(tester).read(historyProvider).entries.first;
      await tester.tap(
        find
            .ancestor(
              of: find.byKey(ValueKey('entry:${first.id}')),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        containerOf(tester).read(calculatorEditorProvider).root,
        first.input,
      );
      expect(find.byType(HistoryStream), findsNothing);
      for (final id in ['plus', 'd4', 'equals']) {
        await tester.tap(find.byKey(ValueKey('key:$id')));
        await tester.pump();
      }
      expect(
        containerOf(tester).read(historyProvider).ans,
        RationalValue.fromInt(6),
      );
    },
  );
}
