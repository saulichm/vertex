import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/graph.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

/// Device formats (concept 12.3): iPhone SE, Pro Max, Android, landscape,
/// split screen, tablet, expanded.
const _sizes = <String, Size>{
  'SE 375×667': Size(375, 667),
  'ProMax 430×932': Size(430, 932),
  'Android 360×800': Size(360, 800),
  'SE landscape 667×375': Size(667, 375),
  'PhoneLand 844×390': Size(844, 390),
  'PhoneLand 923×411': Size(923, 411),
  'PhoneLand 956×440': Size(956, 440),
  'Split 800×360': Size(800, 360),
  'Tablet 820×1180': Size(820, 1180),
  'SmallTablet 1024×600': Size(1024, 600),
  'Foldable 841×701': Size(841, 701),
  'Expanded 840×720': Size(840, 720),
  'Expanded 1400×900': Size(1400, 900),
};

void main() {
  /// Pumps the app at [size] with [textScaler]; overflows throw in
  /// debug builds and make the test fail.
  Future<ProviderContainer> pumpSized(
    WidgetTester tester,
    Size size,
    double textScaler,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: VertexApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScaler)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return containerOf(tester);
  }

  Future<void> exercise(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    // Calculator: input + commit (history, preview, card).
    final editor = container.read(calculatorEditorProvider.notifier);
    editor.replaceInput(
      MathRow([
        const CharNode('1'),
        const CharNode('+'),
        const CharNode('2'),
        const CharNode('×'),
        const CharNode('3'),
        SupNode(exponent: MathRow([CharNode('4')])),
      ]),
    );
    await tester.pump();
    editor.handleAction(const CommitAction());
    await tester.pump();
    // Wait for the tip about leaving the exponent so it does not cover
    // any controls in the following format/area test.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    // History: a sheet, on the phone in landscape beside the keypad.
    await tester.tap(find.textContaining('Show history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final closeHistory = find.byKey(const ValueKey('history:close'));
    if (closeHistory.evaluate().isNotEmpty) {
      await tester.tap(closeHistory);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    // Graph: function + selection + area switch.
    container
        .read(workspaceProvider.notifier)
        .defineFunction(
          'f',
          MathRow([
            const CharNode('x'),
            SupNode(exponent: MathRow([CharNode('2')])),
            const CharNode('−'),
            const CharNode('2'),
          ]),
        );
    container.read(graphSelectionProvider.notifier).select('f', 1);
    // Area switch only with a segment (expanded shows both permanently).
    if (find.text('Graph').evaluate().isNotEmpty) {
      await tester.tap(find.text('Graph').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Calculator').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    } else {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  group('DoD 12.3: no overflows', () {
    for (final entry in _sizes.entries) {
      for (final scaler in [1.0, 1.3]) {
        testWidgets('${entry.key} @ $scaler×', (tester) async {
          final container = await pumpSized(tester, entry.value, scaler);
          await exercise(tester, container);
        });
      }
    }
  });
}
