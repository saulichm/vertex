import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/app/vertex_app.dart';
import 'package:vertex/features/library/definition_detail.dart';
import 'package:vertex/features/library/library_sheet.dart';
import 'package:vertex/state/editor_events.dart';
import 'package:vertex/state/editor_notifier.dart';
import 'package:vertex/state/key_action.dart';
import 'package:vertex/state/workspace.dart';
import 'package:vertex_math/vertex_math.dart';

/// Leaving the definition detail with unsaved changes asks first.
void main() {
  Future<ProviderContainer> openDetail(WidgetTester tester) async {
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
    return container;
  }

  Future<void> tapBack(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(DefinitionDetail),
        matching: find.byKey(const ValueKey('icon:caretLeft')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('without changes ‹ leaves directly', (tester) async {
    await openDetail(tester);
    await tapBack(tester);
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(DefinitionDetail), findsNothing);
  });

  testWidgets('with changes: keep editing stays, discard leaves', (
    tester,
  ) async {
    final container = await openDetail(tester);
    container
        .read(detailEditorProvider.notifier)
        .handleAction(const InsertCharAction('2'));
    await tester.pump();

    await tapBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DefinitionDetail), findsOneWidget);
    expect(container.read(detailEditorProvider).root.nodes, hasLength(2));

    // Android back asks as well.
    // ignore: invalid_use_of_protected_member
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DefinitionDetail), findsNothing);
    expect(find.byType(LibrarySheet), findsOneWidget);
    expect(
      container.read(workspaceProvider).functions['f']!.body,
      MathRow(const [CharNode('x')]),
    );
  });

  testWidgets('saving does not ask', (tester) async {
    final container = await openDetail(tester);
    container
        .read(detailEditorProvider.notifier)
        .handleAction(const InsertCharAction('2'));
    container.read(detailSaveRequestProvider.notifier).bump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(DefinitionDetail), findsNothing);
    expect(container.read(workspaceProvider).functions['f']!.body.length, 2);
  });
}
