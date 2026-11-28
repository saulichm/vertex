import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/calculator/calculator_page.dart';
import 'package:vertex/features/library/definition_detail.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/state/active_editors.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Two-column layout: the calculator keypad and the keypad of the
/// library detail are visible at the same time. Each one types into its
/// own editor; the hardware keyboard follows the detail while it is open.
void main() {
  testWidgets('each keypad types into its own editor', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: VertexApp(locale: Locale('en'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    container
        .read(workspaceProvider.notifier)
        .defineFunction('f', MathRow(const [CharNode('x')]));
    await tester.tap(find.text('ƒ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.descendant(
        of: find.byType(LibrarySheet),
        matching: find.byKey(const ValueKey('icon:caretRight')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(activeEditorsProvider).target, EditorTarget.detail);
    await tester.tap(
      find.descendant(
        of: find.byType(CalculatorPage),
        matching: find.byKey(const ValueKey('key:d7')),
      ),
    );
    await tester.pump();
    expect(container.read(calculatorEditorProvider).root.nodes, const [
      CharNode('7'),
    ]);
    expect(container.read(detailEditorProvider).root.nodes, const [
      CharNode('x'),
    ]);
    await tester.tap(
      find.descendant(
        of: find.byType(DefinitionDetail),
        matching: find.byKey(const ValueKey('icon:caretLeft')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container.read(activeEditorsProvider).target,
      EditorTarget.calculator,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(CalculatorPage),
        matching: find.byKey(const ValueKey('key:d7')),
      ),
    );
    await tester.pump();
    expect(container.read(calculatorEditorProvider).root.nodes, const [
      CharNode('7'),
      CharNode('7'),
    ]);
    expect(container.read(detailEditorProvider).root.nodes, const [
      CharNode('x'),
    ]);
  });
}
