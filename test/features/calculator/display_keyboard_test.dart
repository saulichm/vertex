import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/features/calculator/input_zone.dart';
import 'package:vertex/keypad/pickers.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

void main() {
  Finder key(String id) => find.byKey(ValueKey('key:$id'));
  Future<void> tap(WidgetTester tester, String id) async {
    await tester.tap(key(id));
    await tester.pump();
  }

  Future<void> pumpPhone(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder displayedResult() => find.descendant(
    of: find.byType(InputZone),
    matching: find.byType(FormattedValueView),
  );

  testWidgets(
    '± changes the current operand and can continue with the result',
    (tester) async {
      await pumpPhone(tester);
      for (final id in ['d2', 'mul', 'd3', 'shift', 'rparen', 'equals']) {
        await tap(tester, id);
      }
      final container = containerOf(tester);
      expect(container.read(historyProvider).ans, RationalValue.fromInt(-6));
      for (final id in ['shift', 'rparen']) {
        await tap(tester, id);
      }
      expect(displayedResult(), findsNothing);
      await tap(tester, 'equals');
      expect(container.read(historyProvider).ans, RationalValue.fromInt(6));
    },
  );

  testWidgets(
    'ENG shows powers of a thousand only after = and keeps the format settings',
    (tester) async {
      await pumpPhone(tester);
      final container = containerOf(tester);
      final settings = container.read(settingsProvider);
      for (final id in ['d1', 'd4', 'd5', 'd0', 'd0', 'shift', 'sd']) {
        await tap(tester, id);
      }
      expect(displayedResult(), findsNothing);
      await tap(tester, 'equals');
      await tap(tester, 'shift');
      await tap(tester, 'sd');
      final value = tester.widget<FormattedValueView>(displayedResult());
      expect(value.formatted.integerDigits, '14');
      expect(value.formatted.fractionDigits, '5');
      expect(value.formatted.exponent, 3);
      expect(container.read(historyProvider).ans, RationalValue.fromInt(14500));
      expect(container.read(settingsProvider), settings);
      await tap(tester, 'shift');
      await tap(tester, 'sd');
      expect(
        tester.widget<FormattedValueView>(displayedResult()).formatted.exponent,
        isNull,
      );
    },
  );

  testWidgets(
    'result only after = on its own line, without shifting on tab change',
    (tester) async {
      await pumpPhone(tester);
      final digitRect = tester.getRect(key('d7'));
      final displayRect = tester.getRect(find.byType(InputZone));
      for (final id in ['d1', 'd2', 'd8', 'plus', 'd1', 'd2', 'd7']) {
        await tap(tester, id);
        expect(displayedResult(), findsNothing, reason: id);
        expect(tester.getRect(find.byType(InputZone)), displayRect);
      }
      final editorExpression = find.descendant(
        of: find.byType(MathEditorView),
        matching: find.byType(MathView),
      );
      final inputRect = tester.getRect(editorExpression);
      await tester.tap(find.byKey(const ValueKey('tab:sys')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(displayedResult(), findsNothing);
      // The number system conversion follows the input (128+127).
      expect(find.text('FF'), findsOneWidget);
      expect(tester.getRect(find.byType(InputZone)), displayRect);
      expect(tester.getRect(key('d7')), digitRect);
      await tap(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final resultRect = tester.getRect(displayedResult());
      final entry = containerOf(tester).read(historyProvider).entries.single;
      final expressionRect = tester.getRect(
        find.byKey(ValueKey('entry:${entry.id}')),
      );
      expect(expressionRect, inputRect);
      expect(resultRect.top, greaterThanOrEqualTo(expressionRect.bottom));
      expect(find.text('= 255'), findsOneWidget);
      expect(tester.getRect(find.byType(InputZone)), displayRect);
      expect(tester.getRect(key('d7')), digitRect);
      expect(find.text('FF'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab:std')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(displayedResult()), resultRect);
      expect(tester.getRect(find.byType(InputZone)), displayRect);
      expect(find.text('FF').hitTestable(), findsNothing);
      await tap(tester, 'plus');
      expect(displayedResult(), findsNothing);
      expect(tester.getRect(find.byType(InputZone)), displayRect);
    },
  );

  for (final (label, size) in [
    ('Hochformat', const Size(390, 844)),
    ('Querformat', const Size(760, 390)),
  ]) {
    for (final recall in [false, true]) {
      testWidgets(
        '$label: AC closes ${recall ? "RCL" : "STO"} and keeps the input',
        (tester) async {
          await pumpPhone(tester, size: size);
          await tap(tester, 'd5');
          final original = containerOf(tester).read(calculatorEditorProvider);
          if (recall) {
            await tap(tester, 'shift');
          }
          await tap(tester, 'sto');
          expect(find.byType(LetterPicker), findsOneWidget);
          await tap(tester, 'clear');
          expect(find.byType(LetterPicker), findsNothing);
          expect(containerOf(tester).read(calculatorEditorProvider), original);
          expect(
            containerOf(tester).read(workspaceProvider).variables,
            isEmpty,
          );
          await tap(tester, 'clear');
          expect(
            containerOf(tester).read(calculatorEditorProvider).root.isEmpty,
            isTrue,
          );
        },
      );
    }
  }

  testWidgets('y directly to the right of x, STO/RCL confirm y with one tap', (
    tester,
  ) async {
    await pumpPhone(tester);
    final x = tester.getRect(key('x'));
    final y = tester.getRect(key('y'));
    expect(y.top, x.top);
    expect(y.left - x.right, closeTo(8, 0.01));
    await tap(tester, 'd5');
    await tap(tester, 'sto');
    expect(find.byKey(const ValueKey('letter:confirm')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('letter:y')));
    await tester.pump();
    expect(find.byType(LetterPicker), findsNothing);
    expect(
      containerOf(tester).read(workspaceProvider).variables['y']?.value,
      RationalValue.fromInt(5),
    );
    await tap(tester, 'shift');
    await tap(tester, 'sto');
    await tester.tap(find.byKey(const ValueKey('letter:y')));
    await tester.pump();
    expect(find.byType(LetterPicker), findsNothing);
    await tap(tester, 'mul');
    await tap(tester, 'd2');
    await tap(tester, 'equals');
    expect(
      containerOf(tester).read(historyProvider).ans,
      RationalValue.fromInt(10),
    );
  });

  testWidgets('ENG and S⇔D only change the display of the exact result', (
    tester,
  ) async {
    await pumpPhone(tester);
    for (final id in ['d2', 'shift', 'frac', 'd1', 'right', 'd3', 'equals']) {
      await tap(tester, id);
    }
    await tester.pump(const Duration(milliseconds: 300));
    final container = containerOf(tester);
    final exact = RationalValue(BigInt.from(7), BigInt.from(3));
    expect(container.read(historyProvider).ans, exact);
    await tap(tester, 'sd');
    var value = tester.widget<FormattedValueView>(displayedResult());
    expect(value.formatted.fraction, (BigInt.from(7), BigInt.from(3)));
    await tap(tester, 'shift');
    await tap(tester, 'sd');
    value = tester.widget<FormattedValueView>(displayedResult());
    expect(value.formatted.exponent, 0);
    expect(value.formatted.fraction, isNull);
    await tap(tester, 'sd');
    expect(
      tester.widget<FormattedValueView>(displayedResult()).formatted.fraction,
      isNull,
    );
    await tap(tester, 'sd');
    expect(
      tester.widget<FormattedValueView>(displayedResult()).formatted.fraction,
      (BigInt.from(7), BigInt.from(3)),
    );
    await tap(tester, 'shift');
    await tap(tester, 'sd');
    await tap(tester, 'shift');
    await tap(tester, 'sd');
    value = tester.widget<FormattedValueView>(displayedResult());
    expect(value.formatted.exponent, isNull);
    expect(value.formatted.fraction, isNull);
    expect(container.read(historyProvider).ans, exact);
  });
}
