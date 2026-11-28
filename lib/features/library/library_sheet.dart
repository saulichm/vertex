import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/region.dart';
import '../../design/text_scale.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_dialog.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_segmented.dart';
import '../../design/widgets/vx_sheet.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../keypad/dispatch.dart';
import '../../l10n/src/app_localizations.dart';
import '../../math_render/math_view.dart';
import '../../state/active_editors.dart';
import '../../state/areas.dart';
import '../../state/definitions.dart';
import '../../state/editor_notifier.dart';
import '../../state/key_action.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';
import '../settings/settings_page.dart';
import 'definition_detail.dart';

/// Opens the library as a sheet (detent 90 %, concept 4.3, 5.3).
Future<void> showLibrary(BuildContext context) => VxSheet.show(
  context: context,
  detent: 0.9,
  builder: (context) => const LibrarySheet(),
);

/// Library: functions/variables with lists and detail (concept 5.3).
///
/// A tap inserts at the calculator cursor and closes, `›` opens the
/// detail, swipe left deletes with snackbar undo. As a sidebar
/// (expanded, concept 5.7), [onClose] closes instead of the navigator.
final class LibrarySheet extends ConsumerStatefulWidget {
  /// Creates the library.
  const LibrarySheet({super.key, this.onClose});

  /// Close as a sidebar (`null` = sheet, Navigator.pop).
  final VoidCallback? onClose;

  @override
  ConsumerState<LibrarySheet> createState() => _LibrarySheetState();
}

final class _LibrarySheetState extends ConsumerState<LibrarySheet> {
  int _tab = 0;
  _Route _route = const _ListRoute();

  /// Body the open detail started with (unsaved changes = difference).
  MathRow _detailOriginal = const MathRow();

  /// Leaves the detail on ‹ or back; unsaved changes need a
  /// confirmation first ("Discard changes?").
  Future<void> _requestLeaveDetail() async {
    if (ref.read(detailEditorProvider).root != _detailOriginal) {
      final l10n = AppLocalizations.of(context);
      final discard = await VxDialog.confirm(
        context: context,
        title: l10n.discardTitle,
        message: l10n.discardMessage,
        cancelLabel: l10n.actionKeepEditing,
        confirmLabel: l10n.actionDiscard,
        destructive: true,
      );
      if (!discard || !mounted || _route is! _DetailRoute) return;
    }
    _leaveDetail();
  }

  /// Opens the detail (prefills the editor).
  void _openDetail(String name, bool isFunction, bool isNew) {
    final workspace = ref.read(workspaceProvider);
    final body = isFunction
        ? workspace.functions[name]?.body ?? const MathRow()
        : workspace.variables[name]?.source ?? const MathRow();
    _detailOriginal = body;
    ref.read(detailEditorProvider.notifier).replaceInput(body);
    setState(() => _route = _DetailRoute(name, isFunction, isNew));
  }

  /// Leaves the detail: back to the list.
  void _leaveDetail() => setState(() => _route = const _ListRoute());

  /// Closes (sidebar: callback; sheet: navigator).
  void _close() {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose();
    } else {
      Navigator.of(context).pop();
    }
  }

  /// Inserts `f(□)` and closes (concept 4.4).
  void _insertFunction(String name) =>
      _insertIntoCalculator(FunctionKeyAction(name));

  /// Inserts the variable name and closes (concept 4.4).
  void _insertVariable(String name) =>
      _insertIntoCalculator(InsertCharAction(name));

  /// Inserts into the calculator input via [action], shows the
  /// calculator and closes. Without the area switch the name ended up
  /// invisibly in the input when coming from the graph: the sheet seemed
  /// to close without effect.
  void _insertIntoCalculator(KeyAction action) {
    dispatchKeyAction(ref, action, target: EditorTarget.calculator);
    VxHaptics.play(VxHaptic.light);
    // Switch the area only in the next frame: sheet pop and page switch
    // in the same frame confuse the semantics geometry (Flutter assertion).
    final areas = ref.read(activeAreaProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) => areas.showCalculator());
    _close();
  }

  /// Deletes [name] and shows snackbar undo (list and detail).
  void _delete(String name, bool isFunction) {
    final workspace = ref.read(workspaceProvider);
    final variable = workspace.variables[name];
    final function = workspace.functions[name];
    ref.read(workspaceProvider.notifier).deleteName(name);
    final l10n = AppLocalizations.of(context);
    // The snackbar outlives the sheet: undo must not use its `ref`.
    final container = ProviderScope.containerOf(context, listen: false);
    VxSnackbar.show(
      context,
      text: isFunction
          ? l10n.snackFuncDeleted(name)
          : l10n.snackVarDeleted(name),
      actionLabel: l10n.actionUndo,
      onAction: () {
        VxHaptics.play(VxHaptic.light);
        container
            .read(workspaceProvider.notifier)
            .restoreDefinition(name, variable: variable, function: function);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final content = _content(route);
    // As a sheet: Android back leads from the detail to the list (like
    // ‹) instead of closing the whole library.
    if (widget.onClose != null) return content;
    return PopScope(
      canPop: route is _ListRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestLeaveDetail();
      },
      child: content,
    );
  }

  Widget _content(_Route route) {
    if (route is _DetailRoute) {
      return DefinitionDetail(
        key: ValueKey('detail:${route.name}'),
        name: route.name,
        isFunction: route.isFunction,
        isNew: route.isNew,
        onBack: _requestLeaveDetail,
        onClose: _leaveDetail,
        onDeleted: (name, isFunction) {
          _leaveDetail();
          _delete(name, isFunction);
        },
      );
    }
    // Text only: follows the system text size beyond the app limit.
    return VxScalableText(
      child: _LibraryList(
        tab: _tab,
        onTab: (tab) => setState(() => _tab = tab),
        onDetail: _openDetail,
        onInsertFunction: _insertFunction,
        onInsertVariable: _insertVariable,
        onDelete: _delete,
        onClose: _close,
        namesRoute: widget.onClose == null,
      ),
    );
  }
}

/// Sheet route: list or detail.
sealed class _Route {
  const _Route();
}

final class _ListRoute extends _Route {
  const _ListRoute();
}

final class _DetailRoute extends _Route {
  const _DetailRoute(this.name, this.isFunction, this.isNew);

  final String name;
  final bool isFunction;
  final bool isNew;
}

/// List view: header, tabs, rows, "New function".
class _LibraryList extends ConsumerWidget {
  const _LibraryList({
    required this.tab,
    required this.onTab,
    required this.onDetail,
    required this.onInsertFunction,
    required this.onInsertVariable,
    required this.onDelete,
    required this.onClose,
    required this.namesRoute,
  });

  /// `true` as a sheet (own route), `false` as a sidebar.
  final bool namesRoute;
  final int tab;
  final ValueChanged<int> onTab;
  final void Function(String name, bool isFunction, bool isNew) onDetail;
  final ValueChanged<String> onInsertFunction;
  final ValueChanged<String> onInsertVariable;
  final void Function(String name, bool isFunction) onDelete;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetHeader(
          namesRoute: namesRoute,
          onSettings: () => showSettings(context),
          onClose: onClose,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
          // Fixed height: stays at the app-wide text limit.
          child: VxFixedText(
            child: VxSegmented(
              labels: [l10n.libraryFunctions, l10n.libraryVariables],
              index: tab,
              onChanged: onTab,
            ),
          ),
        ),
        // The segment brings 6 dp of tap area below its track.
        const SizedBox(height: 2),
        Expanded(
          child: tab == 0
              ? _FunctionList(
                  onInsert: onInsertFunction,
                  onDetail: (name) => onDetail(name, true, false),
                  onDelete: (name) => onDelete(name, true),
                  onNew: () {
                    final workspace = ref.read(workspaceProvider);
                    final name = firstFreeName(workspace, funcProposalOrder);
                    if (name == null) {
                      // Never reuse a name: saving would silently
                      // overwrite an existing definition.
                      VxSnackbar.show(context, text: l10n.libraryNoFreeName);
                      return;
                    }
                    onDetail(name, true, true);
                  },
                )
              : _VariableList(
                  onInsert: onInsertVariable,
                  onDetail: (name) => onDetail(name, false, false),
                  onDelete: (name) => onDelete(name, false),
                ),
        ),
      ],
    );
  }
}

/// Sheet header: title, settings, close (concept 5.3).
class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.onSettings,
    required this.onClose,
    required this.namesRoute,
  });

  /// The title names the sheet route (announced when it opens).
  final bool namesRoute;
  final VoidCallback onSettings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: VxTokens.topBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: VxTokens.space16,
          right: VxTokens.space8,
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                namesRoute: namesRoute,
                header: true,
                child: Text(
                  l10n.library,
                  style: VxType.title.copyWith(color: colors.text1),
                ),
              ),
            ),
            _HeaderButton(
              semantics: l10n.librarySettings,
              onTap: onSettings,
              child: VxIcon(VxIconKind.gear, color: colors.text2),
            ),
            _HeaderButton(
              semantics: l10n.libraryClose,
              onTap: onClose,
              child: VxIcon(VxIconKind.x, color: colors.text2),
            ),
          ],
        ),
      ),
    );
  }
}

/// Header button (44 dp hit area).
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.semantics,
    required this.onTap,
    required this.child,
  });

  final String semantics;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          VxHaptics.play(VxHaptic.light);
          onTap();
        },
        child: SizedBox(width: 44, height: 44, child: Center(child: child)),
      ),
    );
  }
}

/// Function list (alphabetical) with "New function".
class _FunctionList extends ConsumerWidget {
  const _FunctionList({
    required this.onInsert,
    required this.onDetail,
    required this.onDelete,
    required this.onNew,
  });

  final ValueChanged<String> onInsert;
  final ValueChanged<String> onDetail;
  final ValueChanged<String> onDelete;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final functions = ref.watch(workspaceProvider.select((w) => w.functions));
    final names = functions.keys.toList()..sort();
    if (names.isEmpty) {
      return _Empty(
        text: l10n.libraryEmptyFunctions,
        actionLabel: l10n.libraryNewFunction,
        onAction: onNew,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: VxTokens.space16),
      itemCount: names.length + 1,
      itemBuilder: (context, index) {
        if (index == names.length) {
          return _NewFunctionButton(onTap: onNew);
        }
        final def = functions[names[index]]!;
        return _FunctionRow(
          key: ValueKey('lib:${def.name}'),
          def: def,
          onInsert: () => onInsert(def.name),
          onDetail: () => onDetail(def.name),
          onDelete: () => onDelete(def.name),
        );
      },
    );
  }
}

/// Function row: color dot, `f(x) = …`, visibility, `›`.
class _FunctionRow extends ConsumerWidget {
  const _FunctionRow({
    super.key,
    required this.def,
    required this.onInsert,
    required this.onDetail,
    required this.onDelete,
  });

  final FunctionDef def;
  final VoidCallback onInsert;
  final VoidCallback onDetail;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final missing = _missingRef(ref.read(workspaceProvider), def.body);
    return Dismissible(
      key: ValueKey('dismiss:${def.name}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: _DeleteBackground(label: l10n.actionDelete),
      // The tap area deliberately does not enclose the buttons:
      // nested onTap handlers would both fire (insert + detail).
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VxTokens.space12),
        child: Row(
          children: [
            Expanded(
              // The body is painted (MathView, without text): screen readers
              // would otherwise get a silent row.
              child: Semantics(
                button: true,
                label: [
                  '${def.name}(x) = ${toSpeech(def.body)}',
                  if (missing != null) l10n.errUnknown(missing),
                ].join(', '),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onInsert,
                  child: Padding(
                    padding: const EdgeInsets.only(left: VxTokens.space16),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: def.visible
                                ? colors.functionColor(def.colorIndex)
                                : colors.text3,
                            shape: BoxShape.circle,
                          ),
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
                              ),
                              if (missing != null)
                                Text(
                                  l10n.errUnknown(missing),
                                  style: VxType.label.copyWith(
                                    color: colors.error,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _RowButton(
              semantics: def.visible
                  ? l10n.libraryHide(def.name)
                  : l10n.libraryShow(def.name),
              onTap: () =>
                  ref.read(workspaceProvider.notifier).toggleVisible(def.name),
              child: VxIcon(
                def.visible ? VxIconKind.eye : VxIconKind.eyeOff,
                color: colors.text2,
              ),
            ),
            _RowButton(
              semantics: l10n.libraryDetail(def.name),
              onTap: onDetail,
              child: VxIcon(VxIconKind.caretRight, color: colors.text2),
            ),
            const SizedBox(width: VxTokens.space8),
          ],
        ),
      ),
    );
  }
}

/// Row button (44 dp hit area).
class _RowButton extends StatelessWidget {
  const _RowButton({
    required this.semantics,
    required this.onTap,
    required this.child,
  });

  final String semantics;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          VxHaptics.play(VxHaptic.light);
          onTap();
        },
        child: SizedBox(width: 44, height: 44, child: Center(child: child)),
      ),
    );
  }
}

/// Variable list (alphabetical).
class _VariableList extends ConsumerWidget {
  const _VariableList({
    required this.onInsert,
    required this.onDetail,
    required this.onDelete,
  });

  final ValueChanged<String> onInsert;
  final ValueChanged<String> onDetail;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final variables = ref.watch(workspaceProvider.select((w) => w.variables));
    final names = variables.keys.toList()..sort();
    if (names.isEmpty) {
      return _Empty(text: l10n.libraryEmptyVariables);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: VxTokens.space16),
      itemCount: names.length,
      itemBuilder: (context, index) {
        final def = variables[names[index]]!;
        return _VariableRow(
          key: ValueKey('lib:${def.name}'),
          def: def,
          onInsert: () => onInsert(def.name),
          onDetail: () => onDetail(def.name),
          onDelete: () => onDelete(def.name),
        );
      },
    );
  }
}

/// Variable row: name, value, time of change, `›`.
class _VariableRow extends ConsumerWidget {
  const _VariableRow({
    super.key,
    required this.def,
    required this.onInsert,
    required this.onDetail,
    required this.onDelete,
  });

  final VariableDef def;
  final VoidCallback onInsert;
  final VoidCallback onDetail;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(numberSettingsProvider);
    final locale = regionLocaleOf(context);
    final value = Formatter.format(def.value, displayFormat(settings, locale))
        .toDisplayString(
          separator: resolveSeparator(settings, locale),
          grouping: settings.digitGrouping,
          includeEquality: false,
        );
    final when = DateFormat.yMd(dateLocaleTag(locale))
        .add_Hm()
        .format(def.updatedAt.toLocal());
    return Dismissible(
      key: ValueKey('dismiss:${def.name}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: _DeleteBackground(label: l10n.actionDelete),
      // The tap area deliberately does not enclose the button (see above).
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VxTokens.space12),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onInsert,
                child: Padding(
                  padding: const EdgeInsets.only(left: VxTokens.space16),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text(
                          def.name,
                          style: VxType.title.copyWith(
                            color: colors.text1,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                      const SizedBox(width: VxTokens.space12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value,
                              style: VxType.body.copyWith(color: colors.text1),
                            ),
                            Text(
                              l10n.varUpdated(when),
                              style: VxType.label.copyWith(color: colors.text2),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _RowButton(
              semantics: l10n.libraryDetail(def.name),
              onTap: onDetail,
              child: VxIcon(VxIconKind.caretRight, color: colors.text2),
            ),
            const SizedBox(width: VxTokens.space8),
          ],
        ),
      ),
    );
  }
}

/// Swipe background: error color, "Delete" on the right.
class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Container(
      color: colors.error,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: VxTokens.space24),
      child: Text(label, style: VxType.label.copyWith(color: colors.onCommit)),
    );
  }
}

/// Empty state with an optional action.
class _Empty extends StatelessWidget {
  const _Empty({required this.text, this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(VxTokens.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: VxType.body.copyWith(color: colors.text2),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: VxTokens.space16),
              _NewFunctionButton(onTap: onAction!),
            ],
          ],
        ),
      ),
    );
  }
}

/// "＋ New function" (ghost button).
class _NewFunctionButton extends StatelessWidget {
  const _NewFunctionButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          VxHaptics.play(VxHaptic.light);
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VxTokens.space16,
            vertical: VxTokens.space12,
          ),
          child: Row(
            // As wide as its content where the width is free: the empty
            // list centers it below its text. A list row stays full width.
            mainAxisSize: MainAxisSize.min,
            children: [
              VxIcon(VxIconKind.plus, color: colors.text2),
              const SizedBox(width: VxTokens.space12),
              Flexible(
                child: Text(
                  AppLocalizations.of(context).libraryNewFunction,
                  style: VxType.body.copyWith(color: colors.text2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Display row `f(x) = body`.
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

/// First undefined name in the body (`null` = all fine, concept 5.3).
String? _missingRef(Workspace workspace, MathRow body) {
  final defined = <String>{
    ...workspace.variables.keys,
    ...workspace.functions.keys,
  };
  final refs = freeDefinitionRefs(body).toList()..sort();
  for (final ref in refs) {
    if (!defined.contains(ref)) return ref;
  }
  return null;
}
