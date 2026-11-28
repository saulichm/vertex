import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../test_harness.dart';

void main() {
  Future<void> pumpCalc(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) => pumpVxFrame(tester, const CalculatorPage(), locale: locale);

  Finder key(String id) => find.byKey(ValueKey('key:$id'));

  Future<void> tapKey(WidgetTester tester, String id) async {
    await tester.tap(key(id));
    await tester.pump();
  }

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('UC6 define and use a function', () {
    testWidgets('f(x) ≔ 3x²+1, then f(2) = 13', (tester) async {
      await pumpCalc(tester);
      await tapTab(tester, 'More');
      // With f undefined, `funcf` starts a definition.
      await tapKey(tester, 'funcf');
      // `x` and power are on the Basic page (school calculator arrangement).
      await tapTab(tester, 'Basic');
      for (final id in ['d3', 'x', 'power', 'd2', 'right', 'plus', 'd1']) {
        await tapKey(tester, id);
      }
      expect(find.text('Defines f(x)'), findsOneWidget);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      final container = containerOf(tester);
      expect(
        container.read(historyProvider).entries.single.kind,
        HistoryKind.functionDefinition,
      );
      expect(container.read(workspaceProvider).functions.keys, contains('f'));
      // Usage: `funcf` now inserts the call.
      await tapTab(tester, 'More');
      await tapKey(tester, 'funcf');
      await tapKey(tester, 'd2');
      expect(find.text('= 13'), findsNothing);
      await tapKey(tester, 'equals');
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        container.read(historyProvider).entries.last.result,
        RationalValue.fromInt(13),
      );
    });
  });

  group('UC7 store a variable', () {
    Future<void> commitFivePlusThree(WidgetTester tester) async {
      for (final id in ['d5', 'plus', 'd3', 'equals']) {
        await tapKey(tester, id);
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> longPressResult(WidgetTester tester) async {
      // The result of the last calculation, in the display.
      final rect = tester.getRect(find.byType(FormattedValueView).first);
      await tester.longPressAt(Offset(rect.right - 30, rect.center.dy));
      await tester.pumpAndSettle();
    }

    testWidgets('long press → store → a, then a×2', (tester) async {
      await pumpCalc(tester);
      await commitFivePlusThree(tester);
      await longPressResult(tester);
      // Context menu.
      expect(find.text('Save as variable'), findsOneWidget);
      await tester.tap(find.text('Save as variable'));
      await tester.pumpAndSettle();
      // The name picker suggests a.
      await tester.tap(find.text('a').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Saved “a”'), findsOneWidget);
      final container = containerOf(tester);
      expect(
        container.read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(8),
      );
      // Usage: a×2 = 16 (`a` via RCL = SHIFT + STO).
      await tapTab(tester, 'Basic');
      await tapKey(tester, 'shift');
      await tapKey(tester, 'sto');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('letter:a')));
      await tester.pump(const Duration(milliseconds: 300));
      await tapKey(tester, 'mul');
      await tapKey(tester, 'd2');
      expect(find.text('= 16'), findsNothing);
      await tapKey(tester, 'equals');
      await tester.pump();
      expect(find.text('= 16'), findsOneWidget);
    });

    testWidgets('a name in use is replaced, with undo', (tester) async {
      await pumpCalc(tester);
      containerOf(tester)
          .read(workspaceProvider.notifier)
          .defineVariable(
            'a',
            MathRow(const [CharNode('1')]),
            RationalValue.fromInt(1),
          );
      await commitFivePlusThree(tester);
      await longPressResult(tester);
      await tester.tap(find.text('Save as variable'));
      await tester.pumpAndSettle();
      // The suggestion is now b; select a (in use, with a dot).
      await tester.tap(find.text('a').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('“a” updated (was 1)'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(
        containerOf(tester).read(workspaceProvider).variables['a']!.value,
        RationalValue.fromInt(1),
      );
    });
  });
}
