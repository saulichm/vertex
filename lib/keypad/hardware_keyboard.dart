import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/haptics.dart';
import '../state/active_editors.dart';
import '../state/editor_events.dart';
import '../state/editor_notifier.dart';
import '../state/key_action.dart';
import '../state/workspace.dart';
import 'dispatch.dart';
import 'letter_picker_state.dart';

/// Hardware keyboard (concept 6.7): intercepts keys globally and fires
/// [KeyAction]s at the active editor.
///
/// Printable characters go through [KeyEvent.character], following the
/// keyboard layout (digits, separator, operators, parentheses, letters
/// with function name conversion); control goes through
/// [LogicalKeyboardKey] (Enter, Backspace, arrows, Esc, Ctrl/Cmd+Z/C/V).
/// Unmapped keys are left to the system. Copy/paste uses the linear
/// text form (appendix A.3); numeric fields (table, range) do not take
/// part.
///
/// The handler sits above the [Navigator] so that it also receives keys
/// while a sheet is open (the sheet's route owns the primary focus).
/// With a route on top, `Esc` closes it; other keys are only delivered
/// to an editor on that route (see [ActiveEditors.target]), never to
/// the calculator or another editor behind it.
class HardwareKeyboardHandler extends ConsumerWidget {
  const HardwareKeyboardHandler({
    super.key,
    required this.child,
    this.navigatorKey,
    this.enabled = true,
  });

  final Widget child;

  /// `false` while no editor is on screen (first launch): keys must not
  /// type into the calculator that is not there yet.
  final bool enabled;

  /// Navigator below the handler (`null`: no route awareness).
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (!enabled) return KeyEventResult.ignored;
        if (event is KeyDownEvent || event is KeyRepeatEvent) {
          return _handle(ref, event);
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }

  KeyEventResult _handle(WidgetRef ref, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final navigator = navigatorKey?.currentState;
    if (navigator != null && navigator.canPop()) {
      if (event.logicalKey == LogicalKeyboardKey.escape &&
          ref.read(letterPickerProvider) == null) {
        if (event is KeyDownEvent) unawaited(navigator.maybePop());
        return KeyEventResult.handled;
      }
      // No editor on the route on top: the calculator behind it is
      // hidden, do not type into it.
      if (_target(ref) == EditorTarget.calculator) {
        return KeyEventResult.ignored;
      }
    }
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      return _shortcut(ref, event.logicalKey, keyboard.isShiftPressed);
    }
    if (_editKey(ref, event.logicalKey)) return KeyEventResult.handled;
    final action =
        _controlAction(event.logicalKey) ??
        (event.character == null ? null : _charAction(event.character!));
    if (action == null) return KeyEventResult.ignored;
    dispatchKeyAction(ref, action);
    return KeyEventResult.handled;
  }

  /// Ctrl/Cmd shortcuts (undo/redo, copy/paste).
  KeyEventResult _shortcut(WidgetRef ref, LogicalKeyboardKey key, bool shift) {
    if (key == LogicalKeyboardKey.keyZ) {
      dispatchKeyAction(ref, shift ? const RedoAction() : const UndoAction());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyY) {
      dispatchKeyAction(ref, const RedoAction());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyC) {
      unawaited(_copy(ref));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyV) {
      unawaited(_paste(ref));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Editor that takes the keys.
  EditorTarget _target(WidgetRef ref) => ref.read(activeEditorsProvider).target;

  /// Editor of the active target (`null` for numeric fields).
  NotifierProvider<EditorNotifier, EditorState>? _activeEditor(WidgetRef ref) =>
      switch (_target(ref)) {
        EditorTarget.calculator => calculatorEditorProvider,
        EditorTarget.graph => graphEditorProvider,
        EditorTarget.detail => detailEditorProvider,
        EditorTarget.range || EditorTarget.table || EditorTarget.point => null,
      };

  /// `Home`/`End` (start/end of the input) and `Delete` (the node to
  /// the right of the cursor, by the rules of ⌫). `true` if handled.
  bool _editKey(WidgetRef ref, LogicalKeyboardKey key) {
    final home = key == LogicalKeyboardKey.home;
    final end = key == LogicalKeyboardKey.end;
    final delete = key == LogicalKeyboardKey.delete;
    if (!home && !end && !delete) return false;
    final provider = _activeEditor(ref);
    if (provider == null) return false;
    final state = ref.read(provider);
    if (delete) {
      // Step over the node, then delete it; nothing to the right: no-op.
      final (moved, feedback) = EditorOps.moveRight(state);
      if (feedback == EditFeedback.ok) {
        dispatchKeyAction(ref, SetCursorAction(moved.cursor));
        dispatchKeyAction(ref, const BackspaceAction());
      }
      return true;
    }
    dispatchKeyAction(
      ref,
      SetCursorAction(Cursor(EditorPath(), home ? 0 : state.root.length)),
    );
    return true;
  }

  /// Control keys without a character.
  KeyAction? _controlAction(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return const CommitAction();
    }
    if (key == LogicalKeyboardKey.backspace) return const BackspaceAction();
    if (key == LogicalKeyboardKey.arrowLeft) return const MoveLeftAction();
    if (key == LogicalKeyboardKey.arrowRight) return const MoveRightAction();
    if (key == LogicalKeyboardKey.escape) return const ClearAction();
    return null;
  }

  /// Printable character (table 6.7; `/` creates a fraction).
  KeyAction? _charAction(String char) {
    if (char.length != 1) return null;
    if (char.compareTo('0') >= 0 && char.compareTo('9') <= 0) {
      return InsertCharAction(char);
    }
    switch (char) {
      case '.':
      case ',':
        return InsertCharAction(char);
      case '+':
        return const InsertCharAction('+');
      case '-':
        return const InsertCharAction('-');
      case '*':
        return const InsertCharAction('*');
      case '/':
        return const FractionAction();
      case '^':
        return const PowerAction();
      case '(':
        return const OpenParenAction();
      case ')':
        return const CloseParenAction();
      case '!':
        return const InsertSymbolAction(SymbolKind.factorial);
      case '%':
        return const InsertSymbolAction(SymbolKind.percent);
      case '=':
        return const CommitAction();
    }
    final lower = char.toLowerCase();
    if (lower.compareTo('a') >= 0 && lower.compareTo('z') <= 0) {
      return TypeLetterAction(lower);
    }
    return null;
  }

  /// Active input as a row (`null` for numeric fields).
  MathRow? _activeRoot(WidgetRef ref) {
    switch (_target(ref)) {
      case EditorTarget.calculator:
        return ref.read(calculatorEditorProvider).root;
      case EditorTarget.graph:
        return ref.read(graphEditorProvider).root;
      case EditorTarget.detail:
        return ref.read(detailEditorProvider).root;
      case EditorTarget.range:
      case EditorTarget.table:
      case EditorTarget.point:
        return null;
    }
  }

  /// Copies the input to the clipboard in linear form; with an empty
  /// calculator input, the result that is on display instead.
  Future<void> _copy(WidgetRef ref) async {
    var root = _activeRoot(ref);
    if (root != null &&
        root.nodes.isEmpty &&
        _target(ref) == EditorTarget.calculator) {
      final result = ref.read(currentCalcProvider)?.result;
      if (result != null) root = MathRow([ValueChipNode(value: result)]);
    }
    if (root == null || root.nodes.isEmpty) return;
    // With the function names, so that pasting reads the text back as
    // the same expression (a variable named like a function).
    final linear = toLinear(
      root,
      userFunctions: ref.read(environmentProvider).functions.keys.toSet(),
    );
    if (linear is! Ok<String, MathError>) return;
    VxHaptics.play(VxHaptic.light);
    await Clipboard.setData(ClipboardData(text: linear.value));
  }

  /// Pastes linear text as input (error: warning).
  Future<void> _paste(WidgetRef ref) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    final userFunctions = ref.read(environmentProvider).functions.keys.toSet();
    final Result<MathRow, MathError> row;
    try {
      row = fromLinear(text, userFunctions: userFunctions);
    } on Object {
      // Clipboard text is untrusted: never let it escape as an error.
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    if (row is! Ok<MathRow, MathError>) {
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    final target = _target(ref);
    final notifier = switch (target) {
      EditorTarget.calculator => ref.read(calculatorEditorProvider.notifier),
      EditorTarget.graph => ref.read(graphEditorProvider.notifier),
      EditorTarget.detail => ref.read(detailEditorProvider.notifier),
      EditorTarget.range || EditorTarget.table || EditorTarget.point => null,
    };
    if (notifier == null) return;
    // At the cursor, as one undo step (the editor gives the feedback).
    notifier.handleAction(InsertExpressionAction(row.value));
  }
}
