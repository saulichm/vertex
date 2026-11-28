import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vertex/design/widgets/vx_dialog.dart';
import 'package:vertex/design/widgets/vx_popover.dart';
import 'package:vertex/design/widgets/vx_sheet.dart';

import '../test_harness.dart';

/// Custom routes without a Scaffold need a Material: otherwise
/// Flutter's error text style applies (yellow double underline, red
/// titles).
void main() {
  TextDecoration? decorationOf(WidgetTester tester, String text) =>
      DefaultTextStyle.of(tester.element(find.text(text))).style.decoration;

  Future<BuildContext> pumpHost(WidgetTester tester) async {
    await pumpVx(tester, const SizedBox.expand());
    return tester.element(find.byType(SizedBox).last);
  }

  testWidgets('VxSheet', (tester) async {
    final context = await pumpHost(tester);
    VxSheet.show<void>(context: context, builder: (_) => const Text('Sheet'));
    await tester.pumpAndSettle();
    expect(decorationOf(tester, 'Sheet'), isNot(TextDecoration.underline));
  });

  testWidgets('VxPopover', (tester) async {
    final context = await pumpHost(tester);
    VxPopover.show<void>(
      context: context,
      anchor: const Rect.fromLTWH(100, 100, 40, 40),
      builder: (_) => const Text('Popover'),
    );
    await tester.pumpAndSettle();
    expect(decorationOf(tester, 'Popover'), isNot(TextDecoration.underline));
  });

  testWidgets('VxDialog', (tester) async {
    final context = await pumpHost(tester);
    VxDialog.confirm(
      context: context,
      title: 'Title',
      message: 'Text',
      cancelLabel: 'Nein',
      confirmLabel: 'Ja',
    );
    await tester.pumpAndSettle();
    expect(decorationOf(tester, 'Title'), isNot(TextDecoration.underline));
  });
}
