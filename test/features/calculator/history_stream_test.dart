import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex_math/vertex_math.dart';

import 'package:vertex/features/calculator/history_stream.dart';
import 'package:vertex/state/history.dart';

import '../../test_harness.dart';

/// Auto-scroll of the history: only for new entries and at launch.
void main() {
  testWidgets('toggling an old entry does not scroll', (tester) async {
    await pumpVx(
      tester,
      const SizedBox(height: 200, child: HistoryStream()),
      locale: const Locale('en'),
    );
    final notifier = containerOf(tester).read(historyProvider.notifier);
    HistoryEntry add() => notifier.addEntry(
      kind: HistoryKind.calculation,
      input: MathRow(const [CharNode('1')]),
      result: RationalValue.fromInt(1),
      angleMode: AngleMode.deg,
    );
    final first = add();
    for (var i = 0; i < 29; i++) {
      add();
    }
    await tester.pumpAndSettle();
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(position().pixels, position().maxScrollExtent);
    expect(position().maxScrollExtent, greaterThan(0));

    position().jumpTo(0);
    await tester.pump();
    notifier.cycleDisplay(first.id);
    await tester.pumpAndSettle();
    expect(position().pixels, 0);

    add();
    await tester.pumpAndSettle();
    expect(position().pixels, position().maxScrollExtent);
  });
}
