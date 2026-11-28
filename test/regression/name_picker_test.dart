import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/calculator/store_as.dart';
import 'package:vertex/state/definitions.dart';

import '../test_harness.dart';

/// "Save as variable": a centered dialog that fits a phone in landscape.
void main() {
  Future<void> open(
    WidgetTester tester,
    Size size, {
    EdgeInsets? padding,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpVx(tester, const SizedBox());
    showVariableNamePicker(
      tester.element(find.byType(Scaffold)),
      proposal: 'b',
      used: {'a'},
    );
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(568, 320), Size(320, 568), Size(390, 844)]) {
    testWidgets('$size: everything visible, cells at least 44 dp', (
      tester,
    ) async {
      await open(tester, size);
      final screen = Offset.zero & size;
      final card = tester.getRect(find.byKey(const ValueKey('namePicker')));
      expect(card.top, greaterThanOrEqualTo(16));
      expect(card.bottom, lessThanOrEqualTo(size.height - 16));
      expect(
        (card.center.dy - size.height / 2).abs(),
        lessThan(1),
        reason: 'centered',
      );
      for (final name in allowedDefinitionNames) {
        final rect = tester.getRect(find.byKey(ValueKey('nameCell:$name')));
        expect(rect.width, greaterThanOrEqualTo(44), reason: name);
        expect(rect.height, greaterThanOrEqualTo(44), reason: name);
        expect(
          card.contains(rect.topLeft) &&
              card.contains(rect.bottomRight - const Offset(1, 1)),
          isTrue,
          reason: '$name inside the card',
        );
      }
      final cancel = tester.getRect(find.text('Cancel'));
      expect(screen.contains(cancel.bottomRight), isTrue);
      expect(card.bottom, greaterThan(cancel.bottom));
      expect(find.text('Save as variable'), findsOneWidget);
    });
  }

  testWidgets('the in-use state is visible and spoken', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('nameUsed:a')), findsOneWidget);
    expect(find.byKey(const ValueKey('nameUsed:b')), findsNothing);
    final used = tester
        .getSemantics(find.byKey(const ValueKey('nameCell:a')))
        .getSemanticsData();
    expect(used.label, 'a');
    expect(used.value, 'in use');
    expect(used.flagsCollection.isButton, isTrue);
    final suggested = tester
        .getSemantics(find.byKey(const ValueKey('nameCell:b')))
        .getSemanticsData();
    expect(suggested.value, isEmpty);
    handle.dispose();
  });

  testWidgets('all names in use: no letter is suggested and a line says '
      'that picking one replaces it', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpVx(tester, const SizedBox());
    final result = showVariableNamePicker(
      tester.element(find.byType(Scaffold)),
      proposal: null,
      used: allowedDefinitionNames.toSet(),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('All names are in use. Picking one replaces it.'),
      findsOneWidget,
    );
    for (final name in allowedDefinitionNames) {
      final data = tester
          .getSemantics(find.byKey(ValueKey('nameCell:$name')))
          .getSemanticsData();
      expect(data.flagsCollection.isSelected, isNot(Tristate.isTrue));
      expect(data.value, 'in use', reason: name);
      expect(find.byKey(ValueKey('nameUsed:$name')), findsOneWidget);
    }
    // Picking stays possible: the caller replaces with undo.
    await tester.tap(find.byKey(const ValueKey('nameCell:a')));
    await tester.pumpAndSettle();
    expect(await result, 'a');
    handle.dispose();
  });

  testWidgets('with a free name there is no such line', (tester) async {
    await open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('namePicker:allInUse')), findsNothing);
  });

  testWidgets('a tap returns the letter', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpVx(tester, const SizedBox());
    final result = showVariableNamePicker(
      tester.element(find.byType(Scaffold)),
      proposal: 'b',
      used: const {},
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nameCell:k')));
    await tester.pumpAndSettle();
    expect(await result, 'k');
  });
}
