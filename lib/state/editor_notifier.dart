import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/haptics.dart';
import 'editor_events.dart';
import 'history.dart';
import 'key_action.dart';
import 'settings.dart';
import 'workspace.dart';

/// Calculator input: editor state, undo/redo, key dispatch, commit.
///
/// Every action that changes content pushes the previous state onto the
/// undo stack (at most 50); redo is discarded on a new action.
final class EditorNotifier extends Notifier<EditorState> {
  /// Creates the editor; [isCalculator] for the calculator input (only
  /// it maintains [currentCalcProvider]).
  EditorNotifier({this.isCalculator = false});

  /// `true` for the calculator input (not the definition editor).
  final bool isCalculator;

  /// Maximum undo depth.
  static const int maxUndo = 50;

  /// Chain rule window for `−` after a commit (concept 6.4).
  static const Duration chainWindow = Duration(milliseconds: 1500);

  final List<EditorState> _past = [];
  final List<EditorState> _future = [];
  bool _justCommitted = false;
  DateTime? _committedAt;

  int _insertPulse = 0;

  /// Counts successful structure insertions (fraction, power, root,
  /// absolute value, function, ×10^). The editor view animates the new
  /// placeholder accordingly (concept 9.9).
  int get insertPulse => _insertPulse;

  @override
  EditorState build() => EditorState.empty();

  /// Sends [action] to the editor (keypad, concept 11.4).
  void handleAction(KeyAction action) {
    if (isCalculator && _handleCurrentCalc(action)) return;
    final original = state;
    EditorState base = original;
    // Chain rule: operator on an empty input after a commit → `ans` in
    // front (concept 6.4). One undo step: the original is pushed once.
    if (original.root.nodes.isEmpty &&
        _justCommitted &&
        _wantsAnsPrefix(action)) {
      final (withAns, feedback) = EditorOps.insertSymbol(
        original,
        SymbolKind.ans,
      );
      if (feedback == EditFeedback.ok) base = withAns;
    }
    _dispatch(base, original, action);
    // New input replaces the displayed calculation.
    if (isCalculator && state.root.nodes.isNotEmpty) {
      ref.read(currentCalcProvider.notifier).clear();
    }
    // The error message disappears on the next input (concept 6.5).
    // Pure navigation leaves it; commit actions manage it themselves
    // (success clears, error sets).
    if (action is! MoveLeftAction &&
        action is! MoveRightAction &&
        action is! SetCursorAction &&
        action is! CommitAction &&
        action is! StoreAsAction) {
      ref.read(commitErrorProvider.notifier).clear();
    }
  }

  /// Keys that act on the displayed calculation (input empty).
  ///
  /// AC discards the display (the history stays). ⌫, ◀ and ▶ bring the
  /// expression back into the input for editing. Returns `true` if
  /// [action] is handled by this.
  bool _handleCurrentCalc(KeyAction action) {
    final current = ref.read(currentCalcProvider);
    if (current == null || state.root.nodes.isNotEmpty) return false;
    switch (action) {
      case ClearAction():
        ref.read(currentCalcProvider.notifier).clear();
        _justCommitted = false;
        ref.read(commitErrorProvider.notifier).clear();
        VxHaptics.play(VxHaptic.light);
        return true;
      case BackspaceAction() || MoveLeftAction() || MoveRightAction():
        replaceInput(current.input);
        return true;
      default:
        return false;
    }
  }

  /// Actions that prepend `ans` after a commit (concept 6.4).
  ///
  /// `−` is excluded (a negative number is possible), except within the
  /// 1.5 s window.
  bool _wantsAnsPrefix(KeyAction action) {
    switch (action) {
      case InsertCharAction(:final char):
        final c = _normalize(char);
        if (_isChainOp(c)) return true;
        if (c != '−' || _committedAt == null) return false;
        final now = ref.read(clockProvider)();
        return now.difference(_committedAt!) < chainWindow;
      case PowerAction():
      case SquareAction():
      case CubeAction():
      case InverseAction():
      case ToggleSignAction():
        return true;
      case InsertSymbolAction(:final kind):
        return kind == SymbolKind.percent || kind == SymbolKind.factorial;
      default:
        return false;
    }
  }

  /// Runs [action] on [base]; [original] is pushed once.
  void _dispatch(EditorState base, EditorState original, KeyAction action) {
    switch (action) {
      case ToggleSignAction():
        _apply(EditorOps.toggleSign(base), original, warnOnReject: true);
      case ToggleEngineeringFormAction():
        final current = isCalculator ? ref.read(currentCalcProvider) : null;
        if (current != null && state.root.isEmpty) {
          ref
              .read(historyProvider.notifier)
              .toggleEngineeringDisplay(current.id);
        }
      case InsertCharAction(:final char):
        _insertChar(base, original, _normalize(char));
      case BaseDigitAction(:final digit):
        _apply(
          EditorOps.insertBaseDigit(base, digit, _inputBase),
          original,
          warnOnReject: true,
        );
      case TypeLetterAction(:final letter):
        _apply(_typeLetter(base, letter), original, warnOnReject: true);
      case InsertSymbolAction(:final kind):
        _apply(
          EditorOps.insertSymbol(base, kind),
          original,
          warnOnReject: true,
        );
      case FractionAction():
        _apply(
          EditorOps.insertFraction(base),
          original,
          warnOnReject: true,
          structural: true,
        );
      case MixedFractionAction():
        _apply(
          EditorOps.insertMixedFraction(base),
          original,
          warnOnReject: true,
          structural: true,
        );
      case PowerAction():
        _apply(
          EditorOps.insertPower(base),
          original,
          warnOnReject: true,
          structural: true,
        );
      case SquareAction():
        _apply(
          EditorOps.insertPower(
            base,
            exponent: MathRow(const [CharNode('2')]),
            cursorInside: false,
          ),
          original,
          warnOnReject: true,
        );
      case CubeAction():
        _apply(
          EditorOps.insertPower(
            base,
            exponent: MathRow(const [CharNode('3')]),
            cursorInside: false,
          ),
          original,
          warnOnReject: true,
        );
      case ToggleResultFormAction():
        _toggleResultForm();
      case DefineFunctionAction(:final name):
        _defineFunction(original, name);
      case InverseAction():
        _apply(
          EditorOps.insertPower(
            base,
            exponent: MathRow(const [CharNode('−'), CharNode('1')]),
            cursorInside: false,
          ),
          original,
          warnOnReject: true,
        );
      case ExpEAction():
        _sequence(base, original, [
          (s) => EditorOps.insertSymbol(s, SymbolKind.e),
          (s) => EditorOps.insertPower(s),
        ], structural: true);
      case Exp10Action():
        _sequence(base, original, [
          (s) => EditorOps.insertChar(s, '1'),
          (s) => EditorOps.insertChar(s, '0'),
          (s) => EditorOps.insertPower(s),
        ], structural: true);
      case RootAction():
        _apply(
          EditorOps.insertRoot(base),
          original,
          warnOnReject: true,
          structural: true,
        );
      case NthRootAction():
        _apply(
          EditorOps.insertRoot(base, withIndex: true),
          original,
          warnOnReject: true,
          structural: true,
        );
      case OpenParenAction():
        _apply(EditorOps.insertParen(base), original, warnOnReject: true);
      case CloseParenAction(:final all):
        _apply(
          EditorOps.closeParen(base, all: all),
          original,
          warnOnReject: true,
        );
      case AbsAction():
        _apply(
          EditorOps.insertAbs(base),
          original,
          warnOnReject: true,
          structural: true,
        );
      case FuncAction(:final function):
        _apply(
          EditorOps.insertFunc(base, function, adoptOperand: true),
          original,
          warnOnReject: true,
          structural: true,
        );
      case SciExpAction():
        _apply(
          EditorOps.insertSciExp(base),
          original,
          warnOnReject: true,
          structural: true,
        );
      case BackspaceAction():
        _apply(
          EditorOps.backspaceLiteral(base, radix: _inputBase),
          original,
          warnOnReject: false,
        );
      case ClearAction():
        _apply(EditorOps.clear(base), original, warnOnReject: false);
      case MoveLeftAction():
        _move(EditorOps.moveLeft(base));
      case MoveRightAction():
        _move(EditorOps.moveRight(base));
      case SetCursorAction(:final cursor):
        _move(EditorOps.setCursor(base, cursor));
      case UndoAction():
        undo();
      case RedoAction():
        redo();
      case CommitAction():
        commit();
      case FunctionKeyAction(:final name):
        _functionKey(base, original, name);
      case StoreAsAction(:final name):
        _storeAs(name);
      case DisplayBaseAction(:final radix):
        // No editor change (no undo): only setting + feedback.
        ref.read(settingsProvider.notifier).setDisplayBase(radix);
        VxHaptics.play(VxHaptic.selection);
      case InsertTextAction(:final text):
        _apply(
          EditorOps.insertRow(
            base,
            MathRow([
              for (final r in text.runes) CharNode(String.fromCharCode(r)),
            ]),
          ),
          original,
          warnOnReject: true,
        );
      case InsertChipAction(:final value):
        _apply(
          EditorOps.insertValueChip(base, value),
          original,
          warnOnReject: true,
        );
      case InsertExpressionAction(:final expression):
        _apply(
          EditorOps.insertRow(base, expression),
          original,
          warnOnReject: true,
          structural: true,
        );
    }
  }

  /// Replaces the input (load from history, examples, "Define").
  void replaceInput(MathRow row) {
    _push(state);
    state = EditorState(root: row, cursor: Cursor(EditorPath(), row.length));
    _justCommitted = false;
    ref.read(commitErrorProvider.notifier).clear();
    if (isCalculator) ref.read(currentCalcProvider.notifier).clear();
  }

  /// Inserts a value chip with [value] at the cursor (point card,
  /// concept 8.3). One undo step.
  void insertValueChip(Value value) {
    _apply(EditorOps.insertValueChip(state, value), state, warnOnReject: true);
  }

  /// Undoes the last change (silent without a stack).
  void undo() {
    if (_past.isEmpty) return;
    _future.add(state);
    state = _past.removeLast();
    _justCommitted = false;
    VxHaptics.play(VxHaptic.light);
  }

  /// Restores what was undone (silent without a stack).
  void redo() {
    if (_future.isEmpty) return;
    _past.add(state);
    state = _future.removeLast();
    _justCommitted = false;
    VxHaptics.play(VxHaptic.light);
  }

  /// Commit (`=`, concept 6.5).
  CommitOutcome commit() => _commit(state);

  /// Commits [s]. For "store as", [typed] is the input the user actually
  /// typed: it stays in place on an error and is the undo step on
  /// success, so the generated `name ≔ …` row never replaces it.
  CommitOutcome _commit(EditorState s, {EditorState? typed}) {
    if (s.root.nodes.isEmpty) return const CommitOutcome(empty: true);
    final env = ref.read(environmentProvider);
    final ans = ref.read(historyProvider).ans;
    final angleMode = ref.read(settingsProvider).angleMode;
    final eval = evaluateEditorInput(
      row: s.root,
      env: env,
      ans: ans,
      angleMode: angleMode,
    );
    if (eval.error != null) return _failCommit(s, eval.error!, typed: typed);
    final statement = eval.statement!;
    // A definition is written first: if the workspace refuses it (a
    // function that would call itself), the commit fails as a whole.
    OverrideInfo? override;
    final definition = switch (statement) {
      ExprStatement() => null,
      VarDefinition(:final name) => NewVariable(
        name: name,
        source: eval.bodyRow ?? const MathRow(),
        value: eval.value!,
      ),
      FuncDefinition(:final name) => NewFunction(
        name: name,
        body: eval.bodyRow ?? const MathRow(),
      ),
    };
    if (definition != null) {
      switch (ref.read(workspaceProvider.notifier).define(definition)) {
        case Defined(
          :final name,
          :final replacedVariable,
          :final replacedFunction,
          :final replaced,
        ):
          if (replaced) {
            override = OverrideInfo(
              name: name,
              variable: replacedVariable,
              function: replacedFunction,
            );
          }
        case DefinitionRejected(:final error):
          return _failCommit(s, error, typed: typed);
        case NoFreeName():
          // A committed definition always names itself.
          throw StateError('definition without a name');
      }
    }
    final history = ref.read(historyProvider.notifier);
    final HistoryEntry entry;
    final Value? value = eval.value;
    switch (statement) {
      case ExprStatement():
        if (eval.resolved!.isFunctionOfX) {
          entry = history.addEntry(
            kind: HistoryKind.function,
            input: s.root,
            angleMode: angleMode,
          );
        } else {
          entry = history.addEntry(
            kind: HistoryKind.calculation,
            input: s.root,
            result: value,
            angleMode: angleMode,
          );
          history.setAns(value!);
        }
      case VarDefinition(:final name):
        entry = history.addEntry(
          kind: HistoryKind.variableDefinition,
          input: s.root,
          definedName: name,
          angleMode: angleMode,
        );
      case FuncDefinition(:final name):
        entry = history.addEntry(
          kind: HistoryKind.functionDefinition,
          input: s.root,
          definedName: name,
          angleMode: angleMode,
        );
    }
    _push(typed ?? s);
    state = EditorState.empty();
    if (isCalculator) ref.read(currentCalcProvider.notifier).show(entry);
    // Only a calculation leaves a result to chain on: after a definition
    // or a function entry, `+` must not pull in an unrelated `ans`.
    _justCommitted = entry.kind == HistoryKind.calculation;
    _committedAt = ref.read(clockProvider)();
    ref.read(commitErrorProvider.notifier).clear();
    VxHaptics.play(VxHaptic.medium);
    ref
        .read(lastCommitProvider.notifier)
        .emit(
          CommitFx(
            inputRow: s.root,
            entryId: entry.id,
            kind: entry.kind,
            value: value,
          ),
        );
    String? tip;
    if (_containsSup(s.root) &&
        !ref.read(settingsProvider).seenTips.contains(TipIds.supExit)) {
      ref.read(settingsProvider.notifier).markTipSeen(TipIds.supExit);
      tip = TipIds.supExit;
      ref.read(tipEventProvider.notifier).emit(tip);
    }
    if (override != null) {
      ref.read(overrideEventProvider.notifier).emit(override);
    }
    // Announce the result as a live region (concept 10.13, commit
    // only; it is sent on the calculator page).
    if (entry.kind == HistoryKind.calculation && value != null) {
      ref.read(announceEventProvider.notifier).emit(value);
    }
    return CommitOutcome(
      entry: entry,
      value: value,
      override: override,
      tip: tip,
    );
  }

  // --Dispatch helpers--

  /// Applies [result]: [original] once onto undo, matching haptics.
  void _apply(
    (EditorState, EditFeedback) result,
    EditorState original, {
    required bool warnOnReject,
    bool structural = false,
  }) {
    final (next, feedback) = result;
    if (feedback == EditFeedback.ok) {
      _push(original);
      // Before `state`: listeners run synchronously and read the pulse.
      if (structural) _insertPulse++;
      state = next;
      _justCommitted = false;
      VxHaptics.play(VxHaptic.light);
    } else if (warnOnReject) {
      VxHaptics.play(VxHaptic.warning);
    }
  }

  /// One cursor step of a caret drag: like ◀/▶, but silent. The view
  /// plays "selection" itself, and only if the caret moved (concept
  /// 9.10). Returns `true` if it did.
  bool dragCursor({required bool right}) {
    final (next, feedback) = right
        ? EditorOps.moveRight(state)
        : EditorOps.moveLeft(state);
    if (feedback != EditFeedback.ok) return false;
    state = next;
    _justCommitted = false;
    return true;
  }

  /// Applies a pure cursor move: no undo step, redo stays available.
  void _move((EditorState, EditFeedback) result) {
    final (next, feedback) = result;
    if (feedback != EditFeedback.ok) return;
    state = next;
    _justCommitted = false;
    VxHaptics.play(VxHaptic.light);
  }

  /// Runs [ops] from [base] as one action (one undo step).
  void _sequence(
    EditorState base,
    EditorState original,
    List<(EditorState, EditFeedback) Function(EditorState)> ops, {
    bool structural = false,
  }) {
    var current = base;
    for (final op in ops) {
      final (next, feedback) = op(current);
      if (feedback == EditFeedback.rejected) {
        VxHaptics.play(VxHaptic.warning);
        return;
      }
      current = next;
    }
    _push(original);
    // Before `state`: listeners run synchronously and read the pulse.
    if (structural) _insertPulse++;
    state = current;
    _justCommitted = false;
    VxHaptics.play(VxHaptic.light);
  }

  void _push(EditorState s) {
    _past.add(s);
    if (_past.length > maxUndo) _past.removeAt(0);
    _future.clear();
  }

  /// Normalize ASCII operators (M2 requires the pretty characters).
  String _normalize(String c) => switch (c) {
    '-' => '−',
    '*' => '×',
    '/' => '÷',
    _ => c,
  };

  /// Number system of the input (Sys page): digits start a base
  /// literal there (`0x…`), see [EditorOps.insertBaseDigit].
  int get _inputBase => ref.read(settingsProvider).displayBase;

  /// A typed letter (hardware keyboard). In HEX/OCT/BIN input the
  /// letters `a`–`f` are digits of the number system, and typing the
  /// prefix by hand (`0x`, `0o`, `0b`) is understood: the keypad has
  /// already added it after the leading `0`.
  (EditorState, EditFeedback) _typeLetter(EditorState base, String letter) {
    final radix = _inputBase;
    if (radix == 10) return EditorOps.typeLetter(base, letter);
    final lower = letter.toLowerCase();
    final row = EditorOps.rowAt(base.root, base.cursor.row);
    if (row != null && lower == prefixOfBase(radix)) {
      final literal = baseLiteralAt(row, base.cursor.index);
      if (literal != null &&
          literal.radix == radix &&
          literal.end == base.cursor.index &&
          literal.end == literal.start + 3 &&
          (row[literal.end - 1] as CharNode).char == '0') {
        // `0` typed → `0x0`; the `x` that follows only confirms the prefix.
        return EditorOps.backspace(base);
      }
    }
    if (isDigitOfBase(lower, radix)) {
      return EditorOps.insertBaseDigit(base, lower, radix);
    }
    return EditorOps.typeLetter(base, letter);
  }

  /// `true` if the cursor is inside or at the end of a base literal.
  bool _inBaseLiteral(EditorState s) {
    final row = EditorOps.rowAt(s.root, s.cursor.row);
    return row != null && baseLiteralAt(row, s.cursor.index) != null;
  }

  void _insertChar(EditorState base, EditorState original, String c) {
    if ((c == '.' || c == ',') && (_inputBase != 10 || _inBaseLiteral(base))) {
      // Base literals are integers (the separator key is disabled too).
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    if (_inputBase != 10 && _isDecimalDigit(c)) {
      _apply(
        EditorOps.insertBaseDigit(base, c, _inputBase),
        original,
        warnOnReject: true,
      );
      return;
    }
    if ((c == '.' || c == ',') && _runEmptyOfDigits(base)) {
      // Separator without a leading digit → `0.` (concept 6.4). On a
      // second separator the model rejects (no stray `0`).
      if (_runHasSeparator(base)) {
        _apply(EditorOps.insertChar(base, c), original, warnOnReject: true);
        return;
      }
      _sequence(base, original, [
        (s) => EditorOps.insertChar(s, '0'),
        (s) => EditorOps.insertChar(s, c),
      ]);
      return;
    }
    _apply(EditorOps.insertChar(base, c), original, warnOnReject: true);
  }

  bool _isDecimalDigit(String c) =>
      c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  bool _isChainOp(String c) =>
      c == '+' || c == '×' || c == '÷' || c == '*' || c == '/';

  /// Number to the left of the cursor (digits/separator) in the current row.
  String _currentRun(EditorState s) {
    final row = EditorOps.rowAt(s.root, s.cursor.row);
    if (row == null) return '';
    final buf = StringBuffer();
    for (var i = s.cursor.index - 1; i >= 0; i--) {
      final node = row[i];
      if (node is! CharNode) break;
      final c = node.char;
      final digit =
          c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
      if (!digit && c != '.' && c != ',') break;
      buf.write(c);
    }
    return buf.toString();
  }

  bool _runEmptyOfDigits(EditorState s) {
    final run = _currentRun(s);
    for (var i = 0; i < run.length; i++) {
      final u = run.codeUnitAt(i);
      if (u >= 48 && u <= 57) return false;
    }
    return true;
  }

  bool _runHasSeparator(EditorState s) {
    final run = _currentRun(s);
    return run.contains('.') || run.contains(',');
  }

  void _functionKey(EditorState base, EditorState original, String name) {
    if (ref.read(workspaceProvider).functions.containsKey(name)) {
      _apply(
        EditorOps.insertFunc(base, UserFunctionRef(name)),
        original,
        warnOnReject: true,
      );
      return;
    }
    // Start of a definition: `f(x) ≔ ` (concept 6.3).
    _sequence(base, original, [
      (s) => EditorOps.insertFunc(s, UserFunctionRef(name)),
      (s) => EditorOps.insertChar(s, 'x'),
      (s) => EditorOps.moveRight(s),
      (s) => EditorOps.insertSymbol(s, SymbolKind.assign),
    ]);
  }

  /// `S⇔D`: toggle the displayed calculation between fraction and decimal.
  ///
  /// Only works while the calculation is in the display after `=` (as on
  /// a school calculator); without a visible alternative (integer,
  /// approximation) only warning haptics.
  void _toggleResultForm() {
    final current = isCalculator ? ref.read(currentCalcProvider) : null;
    if (current == null || state.root.nodes.isNotEmpty) {
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    DisplayOverride? display() => ref
        .read(historyProvider)
        .entries
        .where((e) => e.id == current.id)
        .firstOrNull
        ?.display;
    final before = display();
    ref.read(historyProvider.notifier).cycleDisplay(current.id);
    VxHaptics.play(display() == before ? VxHaptic.warning : VxHaptic.selection);
  }

  /// `f(x) ≔`: redefine [name] (calculator input only).
  ///
  /// The definition head goes in front of the input (an existing head is
  /// renamed); the previous input becomes the body, the cursor is at the
  /// end. One undo step.
  void _defineFunction(EditorState original, String name) {
    if (!isCalculator) {
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    final row = original.root;
    final head = FuncNode(
      function: UserFunctionRef(name),
      args: [
        MathRow(const [CharNode('x')]),
      ],
    );
    final nodes = isDefinitionHead(row)
        ? [head, ...row.nodes.sublist(1)]
        : [head, const SymbolNode(SymbolKind.assign), ...row.nodes];
    _apply(
      (
        EditorState(
          root: MathRow(nodes),
          cursor: Cursor(EditorPath(), nodes.length),
        ),
        EditFeedback.ok,
      ),
      original,
      warnOnReject: true,
    );
  }

  void _storeAs(String name) {
    // Empty input: store the result of the displayed calculation.
    final current = isCalculator ? ref.read(currentCalcProvider) : null;
    final result = current?.kind == HistoryKind.calculation
        ? current?.result
        : null;
    final List<MathNode> body;
    if (state.root.nodes.isNotEmpty) {
      body = state.root.nodes;
    } else if (result != null) {
      body = [ValueChipNode(value: result, sourceHistoryId: current!.id)];
    } else {
      VxHaptics.play(VxHaptic.warning);
      return;
    }
    // Build `name ≔ input` and commit (concept 6.3).
    final def = MathRow([
      CharNode(name),
      SymbolNode(SymbolKind.assign),
      ...body,
    ]);
    _commit(
      EditorState(root: def, cursor: Cursor(EditorPath(), def.length)),
      typed: state,
    );
  }

  CommitOutcome _failCommit(
    EditorState s,
    MathError error, {
    EditorState? typed,
  }) {
    // Cursor to the end of the error row (concept 6.5). A "store as"
    // error keeps the typed input untouched (its paths differ).
    var next = s;
    final at = error.at;
    if (at != null && typed == null) {
      final row = EditorOps.rowAt(s.root, at);
      if (row != null) {
        final (moved, _) = EditorOps.setCursor(s, Cursor(at, row.length));
        next = moved;
      }
    }
    if (next != s) state = next;
    ref.read(commitErrorProvider.notifier).show(error);
    ref.read(commitShakeProvider.notifier).bump();
    VxHaptics.play(VxHaptic.error);
    return CommitOutcome(error: error);
  }

  /// `true` if [row] contains an exponent anywhere (tip, 7.3).
  bool _containsSup(MathRow row) {
    for (final node in row.nodes) {
      if (node is SupNode) return true;
      for (final slot in node.slots) {
        if (_containsSup(slot)) return true;
      }
    }
    return false;
  }
}

/// Calculator input.
final calculatorEditorProvider = NotifierProvider<EditorNotifier, EditorState>(
  () => EditorNotifier(isCalculator: true),
);

/// Definition editor in the library detail (concept 5.3).
///
/// Its own instance with undo/redo; `=` does not trigger a commit but a
/// save request ([detailSaveRequestProvider]).
final detailEditorProvider = NotifierProvider<EditorNotifier, EditorState>(
  EditorNotifier.new,
);

/// Function editor in the graph sheet (concept 5.2, 8.7).
///
/// Its own instance with undo/redo; every valid change is applied live;
/// `=` ends editing ([graphAcceptRequestProvider]).
final graphEditorProvider = NotifierProvider<EditorNotifier, EditorState>(
  EditorNotifier.new,
);
