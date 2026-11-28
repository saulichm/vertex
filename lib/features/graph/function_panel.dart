import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_popover.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../features/table/table_sheet.dart';
import '../../keypad/vertex_keypad.dart';
import '../../l10n/src/app_localizations.dart';
import '../../math_editor/math_editor_view.dart';
import '../../math_render/math_view.dart';
import '../../state/active_editors.dart';
import '../../state/definitions.dart';
import '../../state/editor_events.dart';
import '../../state/editor_notifier.dart';
import '../../state/graph.dart';
import '../../state/workspace.dart';
import '../shared/error_messages.dart';
import 'function_list_sheet.dart';

// --Row actions (shared by sheet and sidebar)--
///
/// Toggle visibility (limit: warning + snackbar).
void toggleFunction(WidgetRef ref, BuildContext context, String name) {
  final ok = ref.read(workspaceProvider.notifier).toggleVisible(name);
  if (ok) {
    VxHaptics.play(VxHaptic.light);
  } else {
    VxHaptics.play(VxHaptic.warning);
    VxSnackbar.show(context, text: AppLocalizations.of(context).graphTooMany);
  }
}

/// Delete with snackbar undo (ends a running edit).
void deleteFunction(WidgetRef ref, BuildContext context, String name) {
  final function = ref.read(workspaceProvider).functions[name];
  ref.read(graphEditProvider.notifier).stop();
  ref.read(workspaceProvider.notifier).deleteName(name);
  final l10n = AppLocalizations.of(context);
  VxSnackbar.show(
    context,
    text: l10n.snackFuncDeleted(name),
    actionLabel: l10n.actionUndo,
    onAction: () {
      VxHaptics.play(VxHaptic.light);
      ref
          .read(workspaceProvider.notifier)
          .restoreDefinition(name, function: function);
    },
  );
}

/// Duplicate under the next free name (none free: message, see
/// [_noFreeName]).
void duplicateFunction(WidgetRef ref, BuildContext context, String name) {
  final workspace = ref.read(workspaceProvider);
  final body = workspace.functions[name]?.body;
  if (body == null) return;
  final result = ref
      .read(workspaceProvider.notifier)
      .define(NewFunction(body: body));
  if (result is NoFreeName) return _noFreeName(context);
  VxHaptics.play(VxHaptic.light);
}

/// Create a new function (next free name, start editing; none free:
/// message, see [_noFreeName]).
void addFunction(WidgetRef ref, BuildContext context) {
  final workspace = ref.read(workspaceProvider);
  final name = firstFreeName(workspace, funcProposalOrder);
  if (name == null) return _noFreeName(context);
  startGraphEdit(ref, name, isNew: true);
}

/// Says that all names are in use. A new function never takes the name
/// of an existing definition: that would replace it.
void _noFreeName(BuildContext context) {
  VxHaptics.play(VxHaptic.warning);
  VxSnackbar.show(
    context,
    text: AppLocalizations.of(context).libraryNoFreeName,
  );
}

/// Starts editing (after switching from another one, if needed).
void startGraphEdit(
  WidgetRef ref,
  String name, {
  required bool isNew,
  MathRow? body,
}) {
  ref.read(graphEditProvider.notifier).stop();
  ref
      .read(graphEditorProvider.notifier)
      .replaceInput(body ?? const MathRow([]));
  ref.read(graphEditProvider.notifier).startEdit(name, isNew: isNew);
}

/// Applies an intermediate state live (valid states immediately).
void liveApplyGraphEdit(
  WidgetRef ref,
  String name,
  bool isNew,
  EditorState editor,
) {
  final workspace = ref.read(workspaceProvider);
  if (!isNew && !workspace.functions.containsKey(name)) {
    // Deleted elsewhere → cancel editing.
    ref.read(graphEditProvider.notifier).stop();
    return;
  }
  final current = workspace.functions[name]?.body;
  if (!isNew && current == editor.root) {
    ref.read(graphEditProvider.notifier).setValid(true);
    return;
  }
  final error = saveDefinition(
    ref,
    name: name,
    isFunction: true,
    body: editor.root,
  );
  ref.read(graphEditProvider.notifier).setValid(error == null);
}

/// Wires the editing state to the editor (shared by sheet and sidebar;
/// only one of them is mounted, so the listeners fire once). Call in
/// `build`.
///
/// Every change of the graph editor is applied live, and `=` ends the
/// edit. [onEditingChanged] tells the host when an edit starts or ends
/// (detent of the sheet, flag for `dispose`).
void listenGraphEditing(
  WidgetRef ref, {
  required void Function(bool editing) onEditingChanged,
}) {
  ref.listen<GraphEditState>(graphEditProvider, (previous, next) {
    if (next.name != null && previous?.name == null) {
      onEditingChanged(true);
    } else if (next.name == null && previous?.name != null) {
      onEditingChanged(false);
    }
  });
  ref.listen<EditorState>(graphEditorProvider, (previous, next) {
    final edit = ref.read(graphEditProvider);
    if (edit.name == null || previous?.root == next.root) return;
    liveApplyGraphEdit(ref, edit.name!, edit.isNew, next);
  });
  ref.listen<int>(graphAcceptRequestProvider, (_, _) {
    // `=`: apply the edit and close.
    if (ref.read(graphEditProvider).name != null) {
      ref.read(graphEditProvider.notifier).stop();
    }
  });
}

// --Content: list or editor--
///
/// Function list with error/empty hints (concept 5.2).
class FunctionListView extends ConsumerWidget {
  const FunctionListView({
    super.key,
    required this.functions,
    required this.edit,
    required this.onToggle,
    required this.onEdit,
    required this.onAdd,
    required this.onDelete,
    required this.onDuplicate,
    this.reportContentHeight = false,
  });

  /// Report the height of the content to
  /// [functionSheetContentProvider] (the sheet sizes itself to it).
  final bool reportContentHeight;

  final Map<String, FunctionDef> functions;
  final GraphEditState edit;
  final void Function(String name) onToggle;
  final void Function(String name) onEdit;
  final VoidCallback onAdd;
  final void Function(String name) onDelete;
  final void Function(String name) onDuplicate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final graph = ref.watch(graphFunctionsProvider);
    final content = Padding(
      padding: const EdgeInsets.only(bottom: VxTokens.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (functions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VxTokens.space16,
                vertical: VxTokens.space16,
              ),
              child: Text(
                AppLocalizations.of(context).graphEmptyList,
                style: VxType.body.copyWith(color: VxColors.of(context).text3),
              ),
            ),
          for (final def in functions.values)
            _FunctionRow(
              def: def,
              dimmed: edit.name == def.name && !edit.valid,
              error: graph.errors[def.name],
              empty: graph.empty.contains(def.name),
              onToggle: () => onToggle(def.name),
              onEdit: () => onEdit(def.name),
              onDelete: () => onDelete(def.name),
              onDuplicate: () => onDuplicate(def.name),
            ),
          _AddRow(onAdd: onAdd),
        ],
      ),
    );
    return SingleChildScrollView(
      child: reportContentHeight
          ? _SizeReporter(
              onHeight: (height) =>
                  ref.read(functionSheetContentProvider.notifier).set(height),
              child: content,
            )
          : content,
    );
  }
}

/// Reports the laid-out height of [child] after the frame.
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderSizeReporter renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    // Providers must not change during layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}

class _FunctionRow extends ConsumerWidget {
  const _FunctionRow({
    required this.def,
    required this.dimmed,
    required this.error,
    required this.empty,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onDuplicate,
  });

  final FunctionDef def;
  final bool dimmed;
  final MathError? error;
  final bool empty;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;

  /// Width of the visibility hit area from the left edge of the row:
  /// margin 16 + dot 14 + gap 12 + a little of the formula's lead-in.
  static const double _dotHitWidth = 48;

  void _menu(BuildContext context, WidgetRef ref) {
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final l10n = AppLocalizations.of(context);
    VxPopover.show<void>(
      context: context,
      anchor: anchor,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MenuRow(
            label: l10n.graphEdit,
            onTap: () {
              Navigator.of(context).pop();
              onEdit();
            },
          ),
          _MenuRow(
            label: l10n.graphTable,
            onTap: () {
              Navigator.of(context).pop();
              final workspace = ref.read(workspaceProvider);
              showTableSheet(
                context,
                ref,
                source: TableSource.graph,
                columns: [
                  // This row's function first (also when it is hidden or
                  // far down the list), then the other visible ones.
                  TableColumn(
                    name: def.name,
                    colorIndex: def.colorIndex,
                    body: def.body,
                  ),
                  for (final entry in workspace.functions.entries)
                    if (entry.value.visible && entry.key != def.name)
                      TableColumn(
                        name: entry.key,
                        colorIndex: entry.value.colorIndex,
                        body: entry.value.body,
                      ),
                ],
              );
            },
          ),
          _MenuRow(
            label: def.visible ? l10n.graphHide : l10n.graphShow,
            onTap: () {
              Navigator.of(context).pop();
              onToggle();
            },
          ),
          _MenuRow(
            label: l10n.graphDuplicate,
            onTap: () {
              Navigator.of(context).pop();
              onDuplicate();
            },
          ),
          _MenuRow(
            label: l10n.actionDelete,
            destructive: true,
            onTap: () {
              Navigator.of(context).pop();
              onDelete();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final opacity = !def.visible || dimmed ? 0.55 : 1.0;
    // The body is painted (MathView): without a label the row would be
    // silent for screen readers. Tap edits, long press opens the menu.
    return Semantics(
      button: true,
      label: '${def.name}(x) = ${toSpeech(def.body)}',
      child: GestureDetector(
        key: ValueKey('graphRow:${def.name}'),
        behavior: HitTestBehavior.opaque,
        // The left end of the row (dot plus its surroundings, at least
        // 44 dp) toggles visibility; the dot alone is 14 dp and a near
        // miss used to open the editor.
        onTapUp: (details) =>
            details.localPosition.dx < _dotHitWidth ? onToggle() : onEdit(),
        onLongPress: () {
          VxHaptics.play(VxHaptic.medium);
          _menu(context, ref);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(
            horizontal: VxTokens.space16,
            vertical: VxTokens.space8,
          ),
          child: Opacity(
            opacity: opacity,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  key: ValueKey('graphDot:${def.name}'),
                  onTap: onToggle,
                  child: _Dot(def: def),
                ),
                const SizedBox(width: VxTokens.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MathView(
                        row: _displayRow(def),
                        fontSize: 17,
                        textColor: colors.text1,
                        secondaryColor: colors.text2,
                        decimalSeparator: watchDecimalSeparator(ref, context),
                      ),
                      if (empty && error == null && def.visible)
                        Text(
                          l10n.graphNotDefined,
                          style: VxType.label.copyWith(color: colors.text3),
                        ),
                    ],
                  ),
                ),
                if (error != null)
                  // The icon alone says nothing to a screen reader: the
                  // label is the error message it would show.
                  Semantics(
                    button: true,
                    label: errorMessage(l10n, error!),
                    child: GestureDetector(
                      onTap: () => VxSnackbar.show(
                        context,
                        text: errorMessage(l10n, error!),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(VxTokens.space8),
                        child: VxIcon(
                          VxIconKind.warning,
                          size: 18,
                          color: colors.error,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Display row `f(x) = body` (like the library, concept 5.2/8.7).
MathRow _displayRow(FunctionDef def) => MathRow([
  FuncNode(
    function: UserFunctionRef(def.name),
    args: const [
      MathRow([CharNode('x')]),
    ],
  ),
  const CharNode('='),
  ...def.body.nodes,
]);

class _Dot extends StatelessWidget {
  const _Dot({required this.def});

  final FunctionDef def;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: def.visible
              ? colors.functionColor(def.colorIndex)
              : Colors.transparent,
          shape: BoxShape.circle,
          border: def.visible
              ? null
              : Border.all(color: colors.text3, width: 1.5),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
              child: Text(
                label,
                style: VxType.body.copyWith(
                  color: destructive ? colors.error : colors.text1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onAdd,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VxTokens.space16,
            vertical: VxTokens.space12,
          ),
          child: Row(
            children: [
              VxIcon(VxIconKind.plus, size: 18, color: colors.text2),
              const SizedBox(width: VxTokens.space12),
              Text(
                AppLocalizations.of(context).graphAddFunction,
                style: VxType.body.copyWith(color: colors.text2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editing area: editor row + keypad (live, concept 5.2).
class EditPaneView extends ConsumerWidget {
  const EditPaneView({
    super.key,
    required this.edit,
    this.onDragUpdate,
    this.onDragEnd,
  });

  final GraphEditState edit;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragEndCallback? onDragEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final name = edit.name ?? 'f';
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: onDragUpdate,
          onVerticalDragEnd: onDragEnd,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: VxTokens.space16,
              vertical: VxTokens.space8,
            ),
            // Fixed height: otherwise the editor view grows along (overflow).
            child: SizedBox(
              height: 72,
              child: Row(
                children: [
                  Text(
                    '$name(x) =',
                    style: VxType.title.copyWith(
                      fontStyle: FontStyle.italic,
                      color: edit.valid ? colors.text1 : colors.error,
                    ),
                  ),
                  const SizedBox(width: VxTokens.space8),
                  Expanded(
                    child: MathEditorView(editorProvider: graphEditorProvider),
                  ),
                ],
              ),
            ),
          ),
        ),
        // The page background as behind the calculator keypad: on the
        // sheet surface the digit keys (same colour in the light theme)
        // would not stand out.
        Expanded(
          child: ColoredBox(
            key: const ValueKey('graphEditKeypadArea'),
            color: colors.bg,
            child: const VertexKeypad.full(target: EditorTarget.graph),
          ),
        ),
      ],
    );
  }
}
