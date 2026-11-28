import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/design/widgets/vx_dialog.dart';
import 'package:vertex/design/widgets/vx_snackbar.dart';
import 'package:vertex/features/calculator/formatted_value.dart';
import 'package:vertex/features/settings/settings_page.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

/// Screen reader behavior of the custom controls (concept 10.13).
void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder inSettings(FinderBase<Element> matching) =>
      find.descendant(of: find.byType(SettingsPage), matching: matching);

  testWidgets('top bar and history toggle: one label, button, tap action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    for (final (finder, label) in [
      (find.text('DEG'), 'DEG'),
      (find.text('Graph'), 'Graph'),
      (find.text('ƒ'), 'Library'),
      (find.textContaining('Show history'), 'Show history'),
    ]) {
      final data = tester.getSemantics(finder).getSemanticsData();
      expect(data.label, label);
      expect(data.flagsCollection.isButton, isTrue, reason: label);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    }
    // The semantic tap opens the history.
    tester
        .getSemantics(find.textContaining('Show history'))
        .owner!
        .performAction(
          tester.getSemantics(find.textContaining('Show history')).id,
          SemanticsAction.tap,
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('History'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('settings: close is labelled, digits are adjustable', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('topBar:settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final close = tester
        .getSemantics(inSettings(find.byKey(const ValueKey('icon:x'))))
        .getSemanticsData();
    expect(close.label, 'Close');
    expect(close.flagsCollection.isButton, isTrue);
    expect(
      tester
          .getSemantics(inSettings(find.text('Settings')))
          .getSemanticsData()
          .flagsCollection
          .namesRoute,
      isTrue,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    container
        .read(settingsProvider.notifier)
        .setFormatMode(NumberFormatMode.fix);
    await tester.pump();
    final stepper = inSettings(find.byKey(const ValueKey('icon:minus')));
    final node = tester.getSemantics(stepper);
    final data = node.getSemanticsData();
    expect(data.label, isNotEmpty);
    expect(data.value, '6');
    expect(data.hasAction(SemanticsAction.increase), isTrue);
    node.owner!.performAction(node.id, SemanticsAction.increase);
    await tester.pump();
    expect(container.read(settingsProvider).formatDigits, 7);
    handle.dispose();
  });

  testWidgets('snackbar: live region, button, longer for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(accessibleNavigation: true),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: GestureDetector(
                onTap: () => VxSnackbar.show(
                  context,
                  text: 'History cleared',
                  actionLabel: 'Undo',
                  onAction: () {},
                ),
                child: const Text('show'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester
          .getSemantics(find.text('History cleared'))
          .getSemanticsData()
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    expect(
      tester
          .getSemantics(find.text('Undo'))
          .getSemanticsData()
          .flagsCollection
          .isButton,
      isTrue,
    );
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Undo'), findsOneWidget, reason: 'still reachable');
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Undo'), findsNothing);
    handle.dispose();
  });

  testWidgets('dialog: title names the route, buttons are buttons', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpVx(tester, const SizedBox());
    VxDialog.confirm(
      context: tester.element(find.byType(Scaffold)),
      title: 'Reset all data?',
      message: 'Everything goes.',
      cancelLabel: 'Cancel',
      confirmLabel: 'Reset',
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(find.text('Reset all data?'))
          .getSemanticsData()
          .flagsCollection
          .namesRoute,
      isTrue,
    );
    for (final label in ['Cancel', 'Reset']) {
      expect(
        tester
            .getSemantics(find.text(label))
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
        reason: label,
      );
    }
    handle.dispose();
  });

  testWidgets('fraction and power-of-ten results have one full label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final fraction = Formatter.format(
      RationalValue(BigInt.one, BigInt.from(3)),
      const FormatSettings(preferFractions: true),
    );
    final sci = Formatter.format(RealValue(1.5e30), const FormatSettings());
    await pumpVx(
      tester,
      Column(
        children: [
          FormattedValueView(
            key: const ValueKey('fraction'),
            formatted: fraction,
            fontSize: 24,
            separator: '.',
          ),
          FormattedValueView(
            key: const ValueKey('sci'),
            formatted: sci,
            fontSize: 24,
            separator: '.',
          ),
        ],
      ),
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey('fraction'))).label,
      '= 1/3',
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey('sci'))).label,
      sci.toDisplayString(separator: '.'),
    );
    expect(sci.exponent, isNotNull);
    handle.dispose();
  });

  testWidgets('the commit error is exposed as a live region', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    final editor = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    ).read(calculatorEditorProvider.notifier);
    editor.handleAction(const InsertCharAction('1'));
    editor.handleAction(const InsertCharAction('÷'));
    editor.handleAction(const InsertCharAction('0'));
    editor.handleAction(const CommitAction());
    await tester.pump();
    final node = find.bySemanticsLabel('Division by zero');
    expect(node, findsOneWidget);
    expect(
      tester.getSemantics(node).getSemanticsData().flagsCollection.isLiveRegion,
      isTrue,
    );
    await tester.pump(const Duration(milliseconds: 300));
    handle.dispose();
  });
}
