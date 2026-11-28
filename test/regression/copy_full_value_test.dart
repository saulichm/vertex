import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/features/calculator/store_as.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex_math/vertex_math.dart';

/// A result that the display rounds can be copied with all digits.
void main() {
  test('exact values keep every digit', () {
    const format = FormatSettings(separator: ',');
    final big = RationalValue(BigInt.from(10).pow(38) + BigInt.one, BigInt.one);
    expect(fullValueText(big, format), '1${'0' * 37}1');
    expect(
      fullValueText(RationalValue(BigInt.from(-1), BigInt.from(3)), format),
      '-1/3',
    );
    expect(fullValueText(RealValue(-1.5), format), '-1,5');
  });

  testWidgets('long press on a rounded result → copy full value', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final editor = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    ).read(calculatorEditorProvider.notifier);
    // 99999999999 × 99999999999 = 9999999999800000000001 (22 digits).
    for (final c in '99999999999×99999999999'.split('')) {
      editor.handleAction(InsertCharAction(c));
    }
    editor.handleAction(const CommitAction());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final rect = tester.getRect(find.byType(FormattedValueView).first);
    await tester.longPressAt(Offset(rect.right - 20, rect.center.dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Save as variable'), findsOneWidget);
    await tester.tap(find.text('Copy full value'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(clipboard, '9999999999800000000001');
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
