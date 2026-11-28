import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/keypad/vertex_keypad.dart';
import 'package:vertex/math_editor/math_editor_view.dart';
import 'package:vertex/math_render/layout.dart';
import 'package:vertex/math_render/math_view.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

import '../test_harness.dart';

/// Rebuilds of [T] while [body] runs.
Future<int> rebuildsOf<T extends Widget>(Future<void> Function() body) async {
  var count = 0;
  debugOnRebuildDirtyWidget = (element, _) {
    if (element.widget is T) count++;
  };
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return count;
}

void main() {
  testWidgets('the insert animation does not rebuild the editor', (
    tester,
  ) async {
    await pumpVxFrame(
      tester,
      const Center(child: SizedBox(width: 300, child: MathEditorView())),
    );
    containerOf(tester)
        .read(calculatorEditorProvider.notifier)
        .handleAction(const FractionAction());
    await tester.pump();
    final rebuilds = await rebuildsOf<MathEditorView>(() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(rebuilds, 0);
    // … but the placeholder still animates.
    final view = tester.widget<MathView>(find.byType(MathView).first);
    expect(view.freshScale, inExclusiveRange(0.8, 1.0));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('an unrelated setting does not rebuild the keypad', (
    tester,
  ) async {
    await pumpVx(tester, const VertexKeypad.full());
    final settings = containerOf(tester).read(settingsProvider.notifier);
    final rebuilds = await rebuildsOf<VertexKeypad>(() async {
      settings.markTipSeen('probe');
      await tester.pump();
    });
    expect(rebuilds, 0);
    final rebuildsForBase = await rebuildsOf<VertexKeypad>(() async {
      settings.setDisplayBase(16);
      await tester.pump();
    });
    expect(rebuildsForBase, 1);
  });

  testWidgets('new constraints reuse the math layout', (tester) async {
    final row = MathRow(const [CharNode('1'), CharNode('2')]);
    Widget host(double width) => Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        child: MathView(row: row),
      ),
    );
    await pumpVx(tester, host(300));
    final render = tester.renderObject<MathRenderObject>(find.byType(MathView));
    final first = render.currentLayout;
    await pumpVx(tester, host(200));
    expect(identical(render.currentLayout, first), isTrue);
  });

  test('the text cache disposes evicted and released painters', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cache = TextMeasureCache(maxSize: 1);
    TextPainter get(String text) => cache.painter(
      text,
      fontSize: 10,
      italic: false,
      tabular: false,
      color: const Color(0xFF000000),
    );
    final a = get('a');
    final b = get('b');
    expect(a.debugDisposed, isTrue);
    expect(b.debugDisposed, isFalse);
    cache.dispose();
    expect(b.debugDisposed, isTrue);
    expect(cache.length, 0);
  });
}
