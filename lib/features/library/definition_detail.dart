import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../keypad/vertex_keypad.dart';
import '../../l10n/src/app_localizations.dart';
import '../../math_editor/math_editor_view.dart';
import '../../state/active_editors.dart';
import '../../state/definitions.dart';
import '../../state/editor_events.dart';
import '../../state/editor_notifier.dart';
import '../../state/workspace.dart';
import '../shared/error_messages.dart';

/// Definition detail (concept 5.3): edit, delete.
///
/// Editor with keypad; `=` saves (validation as on commit). [onClose]
/// returns to the list, [onDeleted] reports the deletion (the list
/// shows snackbar undo).
final class DefinitionDetail extends ConsumerStatefulWidget {
  /// Creates the detail for [name] ([isNew] = newly created).
  const DefinitionDetail({
    super.key,
    required this.name,
    required this.isFunction,
    required this.isNew,
    required this.onBack,
    required this.onClose,
    required this.onDeleted,
  });

  /// Definition name.
  final String name;

  /// `true` = function, `false` = variable.
  final bool isFunction;

  /// `true` = new function (empty body).
  final bool isNew;

  /// ‹ was tapped (the list asks before discarding unsaved changes).
  final VoidCallback onBack;

  /// Returns to the list after saving.
  final VoidCallback onClose;

  /// Reports the deletion of [name] ([isFunction] for the wording).
  final void Function(String name, bool isFunction) onDeleted;

  @override
  ConsumerState<DefinitionDetail> createState() => _DefinitionDetailState();
}

final class _DefinitionDetailState extends ConsumerState<DefinitionDetail> {
  MathError? _error;

  /// Saves the body (error → display, success → list).
  void _save() {
    final body = ref.read(detailEditorProvider).root;
    if (body.nodes.isEmpty) {
      setState(() => _error = const IncompleteExpression());
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    final error = saveDefinition(
      ref,
      name: widget.name,
      isFunction: widget.isFunction,
      body: body,
    );
    if (error != null) {
      setState(() => _error = error);
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    VxHaptics.play(VxHaptic.light);
    widget.onClose();
  }

  /// Reports the deletion (the list deletes + snackbar undo).
  void _delete() {
    VxHaptics.play(VxHaptic.light);
    widget.onDeleted(widget.name, widget.isFunction);
  }

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    ref.listen<int>(detailSaveRequestProvider, (previous, next) {
      if (next != previous) _save();
    });
    ref.listen<EditorState>(detailEditorProvider, (previous, next) {
      if (previous != next && _error != null) {
        setState(() => _error = null);
      }
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          name: widget.name,
          isFunction: widget.isFunction,
          isNew: widget.isNew,
          onClose: widget.onBack,
          onDelete: widget.isNew ? null : _delete,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            VxTokens.space16,
            VxTokens.space8,
            VxTokens.space16,
            VxTokens.space4,
          ),
          child: MathEditorView(
            editorProvider: detailEditorProvider,
            fontSize: 28,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
            child: Text(
              errorMessage(l10n, _error!),
              style: VxType.label.copyWith(color: colors.error),
            ),
          ),
        const SizedBox(height: VxTokens.space8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: VxTokens.space8),
            child: VertexKeypad.full(target: EditorTarget.detail),
          ),
        ),
      ],
    );
  }
}

/// Detail header: back, title (color dot for functions), delete.
class _Header extends ConsumerWidget {
  const _Header({
    required this.name,
    required this.isFunction,
    required this.isNew,
    required this.onClose,
    required this.onDelete,
  });

  final String name;
  final bool isFunction;
  final bool isNew;
  final VoidCallback onClose;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final title = isNew
        ? l10n.detailNewFunction
        : isFunction
        ? '$name(x)'
        : name;
    final colorIndex = isFunction
        ? ref.watch(
            workspaceProvider.select((w) => w.functions[name]?.colorIndex),
          )
        : null;
    return SizedBox(
      height: VxTokens.topBarHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VxTokens.space8),
        child: Row(
          children: [
            _IconButton(
              semantics: l10n.libraryBack,
              onTap: onClose,
              child: VxIcon(VxIconKind.caretLeft, color: colors.text1),
            ),
            if (colorIndex != null) ...[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.functionColor(colorIndex),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: VxTokens.space8),
            ],
            Expanded(
              child: Text(
                title,
                style: VxType.title.copyWith(color: colors.text1),
              ),
            ),
            if (onDelete != null)
              _IconButton(
                semantics: l10n.actionDelete,
                onTap: onDelete!,
                child: VxIcon(VxIconKind.trash, color: colors.error),
              ),
          ],
        ),
      ),
    );
  }
}

/// Round icon button (44 dp hit area).
class _IconButton extends StatelessWidget {
  const _IconButton({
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
