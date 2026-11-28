import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/history_stream.dart';

/// The history button reacts to an imprecise touch as well: a finger
/// that slides a little, or one that pulls at the row.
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

  final show = find.textContaining('Show history');
  final sheet = find.byType(HistoryStream);

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('history:close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('a tap opens the history', (tester) async {
    await pumpApp(tester);
    await tester.tap(show);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sheet, findsOneWidget);
    await close(tester);
    expect(sheet, findsNothing);
    expect(show, findsOneWidget);
  });

  for (final by in const [
    Offset(0, 8),
    Offset(8, 8),
    Offset(0, 20),
    Offset(0, -30),
    Offset(0, 40),
    Offset(25, 0),
  ]) {
    testWidgets('a touch sliding by $by opens it once', (tester) async {
      await pumpApp(tester);
      final gesture = await tester.startGesture(tester.getCenter(show));
      await tester.pump(const Duration(milliseconds: 30));
      await gesture.moveBy(by / 2);
      await tester.pump(const Duration(milliseconds: 30));
      await gesture.moveBy(by / 2);
      await tester.pump(const Duration(milliseconds: 30));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(sheet, findsOneWidget);
      // One sheet: closing it once leaves the calculator.
      await close(tester);
      expect(sheet, findsNothing);
    });
  }
}
