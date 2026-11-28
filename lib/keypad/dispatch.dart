import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/active_editors.dart';
import '../state/editor_events.dart';
import '../state/editor_notifier.dart';
import '../state/key_action.dart';
import '../state/numeric_fields.dart';
import 'letter_picker_state.dart';

/// Names the editor that the keys below it type into.
///
/// Every [VertexKeypad] puts one around its keys, so a keypad always
/// addresses the editor of its own host, whatever else is open.
final class EditorScope extends InheritedWidget {
  const EditorScope({super.key, required this.target, required super.child});

  /// Editor of the enclosing keypad.
  final EditorTarget target;

  /// Editor of the keypad around [context] (`null` outside a keypad).
  static EditorTarget? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EditorScope>()?.target;

  @override
  bool updateShouldNotify(EditorScope oldWidget) => target != oldWidget.target;
}

/// Sends [action] to an editor (concept 10.9, 11.4): to [target] if
/// given, otherwise to the editor of the keypad around the widget of
/// [ref] ([EditorScope]), otherwise to the active one
/// ([ActiveEditors.target], hardware keyboard).
///
/// In the detail, `=` becomes a save request; in the graph, `=` ends
/// editing; "store as" only exists in the calculator (no history
/// context).
void dispatchKeyAction(
  WidgetRef ref,
  KeyAction action, {
  EditorTarget? target,
}) {
  if (action is ClearAction && ref.read(letterPickerProvider) != null) {
    ref.read(letterPickerProvider.notifier).close();
    return;
  }
  final editor =
      target ??
      EditorScope.maybeOf(ref.context) ??
      ref.read(activeEditorsProvider).target;
  switch (editor) {
    case EditorTarget.calculator:
      ref.read(calculatorEditorProvider.notifier).handleAction(action);
    case EditorTarget.detail:
      if (action is CommitAction) {
        ref.read(detailSaveRequestProvider.notifier).bump();
      } else if (action is! StoreAsAction) {
        ref.read(detailEditorProvider.notifier).handleAction(action);
      }
    case EditorTarget.graph:
      if (action is CommitAction) {
        ref.read(graphAcceptRequestProvider.notifier).bump();
      } else if (action is! StoreAsAction) {
        ref.read(graphEditorProvider.notifier).handleAction(action);
      }
    case EditorTarget.range:
      ref.read(rangeFieldsProvider.notifier).handleAction(action);
    case EditorTarget.table:
      ref.read(tableFieldsProvider.notifier).handleAction(action);
    case EditorTarget.point:
      ref.read(pointFieldsProvider.notifier).handleAction(action);
  }
}
