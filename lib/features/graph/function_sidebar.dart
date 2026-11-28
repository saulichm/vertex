import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/colors.dart';
import '../../design/tokens.dart';
import '../../state/graph.dart';
import '../../state/workspace.dart';
import 'function_panel.dart';

/// Function list as a right sidebar (concept 5.6, 320 dp).
///
/// Always shows the list; while editing, the editor with keypad (live,
/// like the edit detent of the sheet). Only one of sheet and sidebar is
/// mounted at a time, so the listeners (edit target, live apply, `=`)
/// fire exactly once.
class FunctionSidebar extends ConsumerStatefulWidget {
  const FunctionSidebar({super.key});

  @override
  ConsumerState<FunctionSidebar> createState() => _FunctionSidebarState();
}

class _FunctionSidebarState extends ConsumerState<FunctionSidebar> {
  /// Editing active (for [dispose], which must not use `ref`).
  bool _editing = false;
  late final GraphEditNotifier _editNotifier;

  @override
  void initState() {
    super.initState();
    _editNotifier = ref.read(graphEditProvider.notifier);
  }

  @override
  void dispose() {
    // The sidebar leaves the tree when the layout changes to the sheet:
    // that ends editing (valid states have been applied live; the
    // invalid rest is discarded).
    if (_editing) _editNotifier.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    listenGraphEditing(ref, onEditingChanged: (editing) => _editing = editing);
    final colors = VxColors.of(context);
    final functions = ref.watch(workspaceProvider.select((w) => w.functions));
    final edit = ref.watch(graphEditProvider);
    return Container(
      key: const ValueKey('functionSidebar'),
      width: VxTokens.graphSidebarWidth,
      decoration: BoxDecoration(
        color: colors.surface1,
        border: Border(left: BorderSide(color: colors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: VxTokens.space8),
        child: edit.name != null
            ? EditPaneView(edit: edit)
            : FunctionListView(
                functions: functions,
                edit: edit,
                onToggle: (name) => toggleFunction(ref, context, name),
                onEdit: (name) => startGraphEdit(
                  ref,
                  name,
                  isNew: false,
                  body: functions[name]?.body,
                ),
                onAdd: () => addFunction(ref, context),
                onDelete: (name) => deleteFunction(ref, context, name),
                onDuplicate: (name) => duplicateFunction(ref, context, name),
              ),
      ),
    );
  }
}
