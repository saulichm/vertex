import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/features/graph/graph_page.dart';

/// Both areas stay in memory (concept 4.3): their State objects survive
/// the tab transition and a change of the layout class.
void main() {
  State calc(WidgetTester tester) =>
      tester.state(find.byType(CalculatorPage, skipOffstage: false));
  State graph(WidgetTester tester) =>
      tester.state(find.byType(GraphPage, skipOffstage: false));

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

  testWidgets('a tab switch keeps both page states', (tester) async {
    await pumpApp(tester);
    final calc0 = calc(tester);
    final graph0 = graph(tester);
    // State of the calculator page: the keypad is collapsed.
    final grip = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('grip'))),
    );
    await grip.moveBy(const Offset(0, 30));
    await grip.up();
    await tester.pump();
    expect(find.byKey(const ValueKey('key:d1')), findsNothing);

    await tester.tap(find.text('Graph'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calc(tester), same(calc0), reason: 'during the transition');
    expect(graph(tester), same(graph0), reason: 'during the transition');
    await tester.pump(const Duration(milliseconds: 400));
    expect(calc(tester), same(calc0), reason: 'after the transition');
    expect(graph(tester), same(graph0), reason: 'after the transition');

    await tester.tap(find.text('Calculator'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(calc(tester), same(calc0));
    expect(graph(tester), same(graph0));
    expect(find.byKey(const ValueKey('key:d1')), findsNothing);
  });

  testWidgets('a layout change keeps both page states', (tester) async {
    await pumpApp(tester);
    final calc0 = calc(tester);
    final graph0 = graph(tester);
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calc(tester), same(calc0));
    expect(graph(tester), same(graph0));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calc(tester), same(calc0));
    expect(graph(tester), same(graph0));
  });
}
