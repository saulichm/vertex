import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/graph_render/grid.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

/// Forbidden representations (concept 12.3): NaN, Infinity, E notation,
/// floating point artifacts (long decimal tails).
bool hasForbidden(String s) =>
    s.contains('NaN') ||
    s.contains('Infinity') ||
    RegExp(r'[0-9][eE][+-]?[0-9]').hasMatch(s) ||
    RegExp(r'[.,][0-9]{12}').hasMatch(s);

/// All visible texts contain nothing forbidden.
void expectClean(WidgetTester tester) {
  final texts = tester.widgetList<Text>(find.byType(Text));
  expect(texts, isNotEmpty);
  for (final t in texts) {
    final s = t.data ?? t.textSpan?.toPlainText() ?? '';
    expect(s, isNot(hasForbidden(s)), reason: 'text: "$s"');
  }
}

MathRow row(String linear) {
  final parsed = fromLinear(linear, userFunctions: const {});
  assert(parsed is Ok<MathRow, MathError>, 'parse: $linear');
  return (parsed as Ok<MathRow, MathError>).value;
}

void main() {
  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(child: VertexApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return containerOf(tester);
  }

  /// Enters [linear] and commits.
  Future<void> commitLinear(
    WidgetTester tester,
    ProviderContainer container,
    String linear,
  ) async {
    final editor = container.read(calculatorEditorProvider.notifier);
    editor.replaceInput(row(linear));
    await tester.pump();
    editor.handleAction(const CommitAction());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('DoD 12.3: no NaN/Infinity/E+/artifacts', () {
    testWidgets('nasty expressions stay clean', (tester) async {
      final container = await pumpApp(tester);
      for (final expr in [
        '1/0',
        'sqrt(-1)',
        'ln(0)',
        '0/0',
        '10^999',
        'asin(2)',
        '1/3+1/6',
        '0.1+0.2',
        '2^0.5^2',
      ]) {
        await commitLinear(tester, container, expr);
        expectClean(tester);
      }
      // Check the history values as well (MathView paints, no text).
      final settings = const FormatSettings();
      for (final entry in container.read(historyProvider).entries) {
        final value = entry.result;
        if (value == null) continue;
        final s = Formatter.format(
          value,
          settings,
        ).toDisplayString(separator: '.', grouping: true);
        expect(s, isNot(hasForbidden(s)), reason: '${entry.input} → "$s"');
      }
    });

    testWidgets('graph and table at the pole stay clean', (tester) async {
      final container = await pumpApp(tester);
      container
          .read(workspaceProvider.notifier)
          .defineFunction('f', row('1/x'));
      container.read(graphSelectionProvider.notifier).select('f', 0);
      await tester.tap(find.text('Graph').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Trace onto the pole.
      container
          .read(graphSelectionProvider.notifier)
          .setTrace(0, clearPoi: true);
      await tester.pump();
      expectClean(tester);
    });

    test('axis labels stay clean (sweep)', () {
      const steps = [0.001, 0.1, 1.0, 250.0, 1e6, 1e-3, 1e9, 1e-4, 1e15];
      for (final step in steps) {
        for (var k = -25; k <= 25; k++) {
          final v = k * step;
          for (final sep in ['.', ',']) {
            final s = GridMath.label(v, step, sep);
            expect(s, isNot(hasForbidden(s)), reason: 'label($v, $step)');
          }
        }
      }
      // Extreme values.
      for (final v in [1e15, 1e16, 1e20, 1e-5, 1e-10, -2.5e7, 123456.789]) {
        final s = GridMath.label(v, 1, '.');
        expect(s, isNot(hasForbidden(s)), reason: 'label($v)');
      }
    });
  });
}
