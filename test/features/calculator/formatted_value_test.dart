import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex_math/vertex_math.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/math_render/math_view.dart';

import '../../test_harness.dart';

void main() {
  Future<void> pumpValue(
    WidgetTester tester,
    FormattedNumber formatted, {
    double fontSize = 24,
  }) => pumpVx(
    tester,
    Center(
      child: FormattedValueView(formatted: formatted, fontSize: fontSize),
    ),
  );

  group('FormattedValueView', () {
    testWidgets('integer as text with equality', (tester) async {
      await pumpValue(
        tester,
        Formatter.format(
          RationalValue.fromInt(1234567),
          const FormatSettings(
            mode: NumberFormatMode.auto,
            digits: 6,
            separator: ',',
            grouping: true,
            preferFractions: false,
          ),
        ),
      );
      expect(find.text('= 1 234 567'), findsOneWidget);
    });

    testWidgets('rounded value with ≈', (tester) async {
      await pumpValue(
        tester,
        Formatter.format(
          RealValue(1 / 3),
          const FormatSettings(
            mode: NumberFormatMode.auto,
            digits: 6,
            separator: ',',
            grouping: true,
            preferFractions: false,
          ),
        ),
      );
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.data, startsWith('≈ '));
      expect(find.byType(MathView), findsNothing);
    });

    testWidgets('fraction as a 2D fraction (concept 7.6)', (tester) async {
      await pumpValue(
        tester,
        Formatter.format(
          RationalValue(BigInt.one, BigInt.from(3)),
          const FormatSettings(
            mode: NumberFormatMode.auto,
            digits: 6,
            separator: ',',
            grouping: true,
            preferFractions: false,
          ),
          override: DisplayOverride.fraction,
        ),
      );
      final math = tester.widget<MathView>(find.byType(MathView));
      expect(math.row.nodes.single, isA<FractionNode>());
      expect(find.text('= '), findsOneWidget);
    });

    testWidgets('power of ten as ×10ⁿ (concept 7.6)', (tester) async {
      await pumpValue(
        tester,
        Formatter.format(
          RationalValue(BigInt.from(150000), BigInt.one),
          const FormatSettings(
            mode: NumberFormatMode.sci,
            digits: 2,
            separator: ',',
            grouping: false,
            preferFractions: false,
          ),
        ),
      );
      final math = tester.widget<MathView>(find.byType(MathView));
      expect(math.row.nodes.last, isA<SciExpNode>());
      final text = tester.widget<Text>(find.text('= '));
      expect(text, isNotNull);
    });

    testWidgets('negative fraction with a minus', (tester) async {
      await pumpValue(
        tester,
        Formatter.format(
          RationalValue(BigInt.from(-7), BigInt.from(12)),
          const FormatSettings(
            mode: NumberFormatMode.auto,
            digits: 6,
            separator: ',',
            grouping: true,
            preferFractions: false,
          ),
          override: DisplayOverride.fraction,
        ),
      );
      final math = tester.widget<MathView>(find.byType(MathView));
      expect(math.row.nodes.length, 2);
      expect((math.row.nodes[0] as CharNode).char, '−');
      expect(math.row.nodes[1], isA<FractionNode>());
    });
  });
}
