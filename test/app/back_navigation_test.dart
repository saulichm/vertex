import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/state/areas.dart';
import 'package:vertex/state/graph.dart';

import '../test_harness.dart';

/// Android back: first close editing, then go to the calculator, only
/// after that leave the app (previously back in the graph editor quit
/// the app immediately).
void main() {
  testWidgets('back closes graph editing, then goes to the calculator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(child: VertexApp()));
    await tester.pump();
    final container = containerOf(tester);
    container.read(activeAreaProvider.notifier).showGraph();
    await tester.pump(const Duration(milliseconds: 400));
    container.read(graphEditProvider.notifier).startEdit('f', isNew: true);
    await tester.pump(const Duration(milliseconds: 400));

    // ignore: invalid_use_of_protected_member
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(graphEditProvider).name, isNull);
    expect(container.read(activeAreaProvider), AppArea.graph);

    // ignore: invalid_use_of_protected_member
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(activeAreaProvider), AppArea.calculator);
  });
}
