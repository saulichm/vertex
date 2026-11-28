import '../foundation/chars.dart';
import '../foundation/function_ref.dart';
import '../foundation/path.dart';
import '../number/value.dart';
import '../syntax/builtins.dart';
import 'base_literal.dart';
import 'cursor.dart';
import 'nodes.dart';
import 'state.dart';

/// Editor operation: state → (state, feedback).
typedef _EditorOp = (EditorState, EditFeedback) Function(EditorState);

/// Pure editor operations `EditorState → (EditorState, EditFeedback)`
/// (concept 7.3–7.5, 11.1).
///
/// All operations return copy-on-write copies; the input state stays
/// unchanged. The rule is: `rejected` exactly when the state has not
/// changed. Every operation except [backspace] clears a structure mark;
/// [backspace] with a mark set deletes the marked structure.
///
/// Operations assume a valid state (cursor path resolvable, index in
/// range); only [setCursor] validates external positions.
abstract final class EditorOps {
  /// Inserts the character [c] at the cursor position.
  ///
  /// Allowed: `0`–`9`, `.`/`,`, `+ − × ÷`, `a`–`z`. A decimal separator
  /// is rejected if the number to the left of the cursor already contains
  /// one (B.4). ASCII `-` is not accepted (callers normalize to `−`).
  static (EditorState, EditFeedback) insertChar(EditorState s, String c) {
    if (!_isInsertableChar(c)) return (s, EditFeedback.rejected);
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    if ((c == '.' || c == ',') && _runHasSeparator(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final nodes = [...row.nodes]..insert(s.cursor.index, CharNode(c));
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row, s.cursor.index + 1),
      ),
    );
  }

  /// Types the digit [digit] in the number system [radix] (Sys input).
  ///
  /// Decimal works like [insertChar]. Otherwise the digit is appended to
  /// a base literal at the cursor (also directly after the prefix) or
  /// starts a new one with the prefix (`0x`, `0b`, `0o`), as one undo
  /// step. Rejected are digits outside the base and positions where the
  /// literal would merge with a neighboring number or name (`12|`, `|a`).
  static (EditorState, EditFeedback) insertBaseDigit(
    EditorState s,
    String digit,
    int radix,
  ) {
    final c = digit.toLowerCase();
    if (radix == 10) {
      return _isDigit(c) ? insertChar(s, c) : (s, EditFeedback.rejected);
    }
    if (radix != 2 && radix != 8 && radix != 16) {
      return (s, EditFeedback.rejected);
    }
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    final literal = baseLiteralAt(row, index);
    if (literal != null) {
      if (!isDigitOfBase(c, literal.radix)) return (s, EditFeedback.rejected);
      return insertChar(s, c);
    }
    if (!isDigitOfBase(c, radix)) return (s, EditFeedback.rejected);
    bool merges(MathNode node) =>
        node is CharNode &&
        (_isDigitOrSeparator(node.char) || _isLower(node.char));
    if (index > 0 && merges(row[index - 1])) return (s, EditFeedback.rejected);
    if (index < row.length && merges(row[index])) {
      return (s, EditFeedback.rejected);
    }
    return insertRow(
      s,
      MathRow([
        const CharNode('0'),
        CharNode(prefixOfBase(radix)),
        CharNode(c),
      ]),
    );
  }

  /// Backspace that treats base prefixes as a unit (Sys input).
  ///
  /// If the deleted digit is the only one of its literal (`0xF|`), the
  /// prefix goes with it. With non-decimal input ([radix] ≠ 10),
  /// backspace directly after a prefix without digits (`0x|`) deletes the
  /// whole prefix; in decimal, `0x` stays `0·x` there. If digits still
  /// follow the prefix (`0x|FF`, `0|xFF`), it is rejected: without the
  /// prefix they would become names. Otherwise like [backspace].
  static (EditorState, EditFeedback) backspaceLiteral(
    EditorState s, {
    int radix = 10,
  }) {
    if (s.markedStructure != null) return backspace(s);
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) return backspace(s);
    final index = s.cursor.index;
    for (final span in baseLiteralSpans(row)) {
      // `0|xFF`: without the `0` the prefix and digits would become names.
      if (index == span.start + 1 && span.end > span.start + 2) {
        return (s, EditFeedback.rejected);
      }
    }
    final literal = baseLiteralAt(row, index);
    if (literal == null) return backspace(s);
    final digitsStart = literal.start + 2;
    int? removeTo;
    if (index == digitsStart) {
      if (literal.end > digitsStart) return (s, EditFeedback.rejected);
      if (radix != 10) removeTo = digitsStart;
    } else if (index == digitsStart + 1 && literal.end == index) {
      removeTo = index;
    }
    if (removeTo == null) return backspace(s);
    final nodes = [...row.nodes]..removeRange(literal.start, removeTo);
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row, literal.start),
      ),
    );
  }

  /// Changes the sign of the operand at the cursor; empty starts with a minus.
  static (EditorState, EditFeedback) toggleSign(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    var start = s.cursor.index;
    while (start > 0 && !_isSeparator(row[start - 1])) {
      start--;
    }
    final nodes = [...row.nodes];
    var cursor = s.cursor.index;
    final before = start > 0 ? nodes[start - 1] : null;
    final unary = start == 1 || (start > 1 && _isSeparator(nodes[start - 2]));
    if (before == const CharNode('−') && unary) {
      nodes.removeAt(start - 1);
      cursor--;
    } else if (start < cursor && before == const CharNode('−')) {
      nodes[start - 1] = const CharNode('+');
    } else if (start < cursor && before == const CharNode('+')) {
      nodes[start - 1] = const CharNode('−');
    } else if (start == cursor &&
        start < nodes.length &&
        nodes[start] == const CharNode('−')) {
      nodes.removeAt(start);
    } else {
      nodes.insert(start, const CharNode('−'));
      cursor++;
    }
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row, cursor),
      ),
    );
  }

  /// Inserts the symbol [kind] at the cursor position.
  static (EditorState, EditFeedback) insertSymbol(
    EditorState s,
    SymbolKind kind,
  ) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final nodes = [...row.nodes]..insert(s.cursor.index, SymbolNode(kind));
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row, s.cursor.index + 1),
      ),
    );
  }

  /// Inserts a fraction (smart fraction, 7.3).
  ///
  /// If there is an operand on the left (the longest node sequence up to
  /// the next operator `+ − × ÷ ≔` or the start of the row), it is moved
  /// into the numerator and the cursor goes into the denominator.
  /// Otherwise: an empty fraction, cursor in the numerator.
  static (EditorState, EditFeedback) insertFraction(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    final start = _operandStart(row, index);
    if (start < index) {
      final frac = FractionNode(
        numerator: MathRow(row.nodes.sublist(start, index)),
      );
      final nodes = [
        ...row.nodes.sublist(0, start),
        frac,
        ...row.nodes.sublist(index),
      ];
      return _done(
        s,
        EditorState(
          root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
          cursor: Cursor(s.cursor.row.child(PathStep(start, 1)), 0),
        ),
      );
    }
    final nodes = [...row.nodes]..insert(index, const FractionNode());
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Mixed fraction; takes over an integer to the left of the cursor.
  static (EditorState, EditFeedback) insertMixedFraction(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final end = s.cursor.index;
    var start = end;
    while (start > 0 &&
        row[start - 1] is CharNode &&
        _isDigit((row[start - 1] as CharNode).char)) {
      start--;
    }
    // Decimal and base literals are not an integer for this template.
    if (start > 0 &&
        row[start - 1] is CharNode &&
        (_isLower((row[start - 1] as CharNode).char) ||
            (row[start - 1] as CharNode).char == '.' ||
            (row[start - 1] as CharNode).char == ',')) {
      start = end;
    }
    final whole = MathRow(row.nodes.sublist(start, end));
    final nodes = [
      ...row.nodes.sublist(0, start),
      FractionNode(whole: whole),
      ...row.nodes.sublist(end),
    ];
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(
          s.cursor.row.child(PathStep(start, whole.isEmpty ? 0 : 1)),
          0,
        ),
      ),
    );
  }

  /// Inserts a power after the last element on the left (7.3).
  ///
  /// [exponent] prefills the exponent (`x²`, `x⁻¹`); [cursorInside]
  /// `false` puts the cursor after the `Sup` (for a prefilled exponent).
  /// If there is nothing or an operator on the left, an empty placeholder
  /// base (`Paren`) is inserted first and then the `Sup`; the cursor is
  /// then in the base.
  static (EditorState, EditFeedback) insertPower(
    EditorState s, {
    MathRow? exponent,
    bool cursorInside = true,
  }) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    final exp = exponent ?? const MathRow();
    if (index > 0 && !_isSeparator(row[index - 1])) {
      final nodes = [...row.nodes]..insert(index, SupNode(exponent: exp));
      return _done(
        s,
        EditorState(
          root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
          cursor: cursorInside
              ? Cursor(s.cursor.row.child(PathStep(index, 0)), 0)
              : Cursor(s.cursor.row, index + 1),
        ),
      );
    }
    final nodes = [...row.nodes]
      ..insertAll(index, [const ParenNode(), SupNode(exponent: exp)]);
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Inserts a root (7.3).
  ///
  /// Roots never enclose the left operand. With [withIndex] the cursor is
  /// first in the index, otherwise in the radicand.
  static (EditorState, EditFeedback) insertRoot(
    EditorState s, {
    bool withIndex = false,
  }) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    final node = withIndex
        ? RootNode(index: const MathRow())
        : const RootNode();
    final nodes = [...row.nodes]..insert(index, node);
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Creates an empty parenthesis; the cursor is inside it (7.3).
  ///
  /// Text to the right of the cursor is not enclosed.
  static (EditorState, EditFeedback) insertParen(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    final nodes = [...row.nodes]..insert(index, const ParenNode());
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Leaves the innermost `Paren` or function call (7.3).
  ///
  /// As on a school calculator, `)` also closes the parenthesis of
  /// `sin(…)`, `log(…)` etc.: afterwards the cursor is behind the call.
  /// Returns [s] unchanged if the cursor is not inside a `Paren`/`Func`.
  /// With [all] the cursor ends up behind the outermost enclosing
  /// parenthesis.
  static (EditorState, EditFeedback) closeParen(
    EditorState s, {
    bool all = false,
  }) {
    final steps = s.cursor.row.steps;
    Cursor? closed;
    for (var i = steps.length - 1; i >= 0; i--) {
      final parentPath = EditorPath(steps.sublist(0, i));
      final parent = rowAt(s.root, parentPath);
      final step = steps[i];
      if (parent == null ||
          step.nodeIndex < 0 ||
          step.nodeIndex >= parent.length) {
        return (s, EditFeedback.rejected);
      }
      final node = parent[step.nodeIndex];
      if (node is ParenNode || node is FuncNode) {
        closed = Cursor(parentPath, step.nodeIndex + 1);
        if (!all) break;
      }
    }
    return closed == null
        ? (s, EditFeedback.rejected)
        : _done(s, EditorState(root: s.root, cursor: closed));
  }

  /// Creates an empty absolute value; the cursor is inside it.
  static (EditorState, EditFeedback) insertAbs(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    final nodes = [...row.nodes]..insert(index, const AbsNode());
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Inserts a function call; the cursor is in the first slot (7.3).
  ///
  /// [function] is a builtin of the [Builtins] registry or a user
  /// function (named by exactly one lowercase letter). Structural
  /// builtins (`sqrt`, `root`), unknown IDs and invalid user names are
  /// rejected.
  /// The parentheses belong to the node.
  ///
  /// With [adoptOperand], a two-argument builtin (`nCr`, `nPr`, `mod`,
  /// `div`, `gcd`, `lcm`, `min`, `max`) takes the operand to the left of
  /// the cursor as its first argument, like the smart fraction: `10` +
  /// `nCr` gives `nCr(10, ▏)`. Without an operand the template stays
  /// empty.
  static (EditorState, EditFeedback) insertFunc(
    EditorState s,
    FunctionRef function, {
    bool adoptOperand = false,
  }) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    int arity;
    MathRow? base;
    switch (function) {
      case UserFunctionRef(:final name):
        if (!_isLower(name)) return (s, EditFeedback.rejected);
        arity = 1;
      case BuiltinRef(:final id):
        final builtin = Builtins.byId[id];
        if (builtin == null || builtin.kind != BuiltinKind.function) {
          return (s, EditFeedback.rejected);
        }
        arity = builtin.arity;
        if (id == 'log_base') {
          // The linear arity 2 splits into base + one argument.
          base = const MathRow();
          arity = 1;
        }
    }
    final node = FuncNode(
      function: function,
      base: base,
      args: List.generate(arity, (_) => const MathRow()),
    );
    final index = s.cursor.index;
    if (adoptOperand && base == null && arity == 2) {
      final start = _operandStart(row, index);
      if (start < index) {
        final filled = FuncNode(
          function: function,
          args: [MathRow(row.nodes.sublist(start, index)), const MathRow()],
        );
        final nodes = [
          ...row.nodes.sublist(0, start),
          filled,
          ...row.nodes.sublist(index),
        ];
        return _done(
          s,
          EditorState(
            root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
            cursor: Cursor(s.cursor.row.child(PathStep(start, 1)), 0),
          ),
        );
      }
    }
    final nodes = [...row.nodes]..insert(index, node);
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: node.slots.isEmpty
            ? Cursor(s.cursor.row, index + 1)
            : Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Types the letter [letter] (hardware keyboard, concept 6.7).
  ///
  /// Like [insertChar], but: if the lowercase letters to the left of the
  /// cursor then end in a builtin name (`sin`, `sqrt`, `ln`, `pi`, `ans`,
  /// …), that name is replaced by the function template or symbol
  /// (`sqrt` → root, `root` → root with index). The longest such ending
  /// wins and the letters before it stay variables (`xsin` → `x·sin(`,
  /// `asin` → `asin(`). An `h` typed first into an empty `sin(`, `cos(`,
  /// `tan(` (or their inverses) turns it into the hyperbolic function,
  /// so `sinh` can be typed. Single letters stay variables; unknown runs
  /// stay as they are. If the conversion fails, the letters stay (no
  /// loss of input).
  static (EditorState, EditFeedback) typeLetter(EditorState s, String letter) {
    final lower = letter.toLowerCase();
    if (lower.length != 1 || !_isLower(lower)) {
      return (s, EditFeedback.rejected);
    }
    if (lower == 'h') {
      final hyperbolic = _upgradeToHyperbolic(s);
      if (hyperbolic != null) return _done(s, hyperbolic);
    }
    final (inserted, feedback) = insertChar(s, lower);
    if (feedback != EditFeedback.ok) return (inserted, feedback);
    final row = rowAt(inserted.root, inserted.cursor.row);
    if (row == null) return (inserted, EditFeedback.ok);
    // Longest lowercase run to the left of the cursor.
    var start = inserted.cursor.index;
    final chars = <String>[];
    while (start > 0) {
      final node = row[start - 1];
      if (node is! CharNode || !_isLower(node.char)) break;
      start--;
      chars.add(node.char);
    }
    final run = chars.reversed.join();
    // Longest ending of the run that is a known name.
    for (var from = 0; from + 2 <= run.length; from++) {
      final replacement = _typedReplacement(run.substring(from));
      if (replacement == null) continue;
      var current = inserted;
      for (var i = from; i < run.length; i++) {
        final (next, fb) = backspace(current);
        if (fb != EditFeedback.ok) return (inserted, EditFeedback.ok);
        current = next;
      }
      final (done, fb) = replacement(current);
      if (fb != EditFeedback.ok) return (inserted, EditFeedback.ok);
      return (done, EditFeedback.ok);
    }
    return (inserted, EditFeedback.ok);
  }

  /// Functions that have a hyperbolic variant named `<id>h`.
  static const Set<String> _hyperbolicBases = {
    'sin',
    'cos',
    'tan',
    'asin',
    'acos',
    'atan',
  };

  /// [s] with the enclosing empty `sin(|)` (etc.) turned into `sinh(|)`,
  /// or `null` if the cursor is not in such a call.
  static EditorState? _upgradeToHyperbolic(EditorState s) {
    final steps = s.cursor.row.steps;
    if (steps.isEmpty || s.cursor.index != 0) return null;
    final parentPath = EditorPath(steps.sublist(0, steps.length - 1));
    final parent = rowAt(s.root, parentPath);
    final step = steps.last;
    if (parent == null ||
        step.nodeIndex < 0 ||
        step.nodeIndex >= parent.length) {
      return null;
    }
    final node = parent[step.nodeIndex];
    if (node is! FuncNode ||
        node.base != null ||
        node.args.length != 1 ||
        !node.args[0].isEmpty) {
      return null;
    }
    final function = node.function;
    if (function is! BuiltinRef ||
        !_hyperbolicBases.contains(function.id) ||
        !Builtins.byId.containsKey('${function.id}h')) {
      return null;
    }
    final nodes = [...parent.nodes];
    nodes[step.nodeIndex] = FuncNode(
      function: BuiltinRef('${function.id}h'),
      args: node.args,
    );
    return EditorState(
      root: _withRowAt(s.root, parentPath, MathRow(nodes)),
      cursor: s.cursor,
    );
  }

  /// Replacement op for a typed run (`null` = leave as is).
  static _EditorOp? _typedReplacement(String run) {
    switch (run) {
      case 'sqrt':
        return (s) => insertRoot(s);
      case 'root':
        return (s) => insertRoot(s, withIndex: true);
      case 'pi':
        return (s) => insertSymbol(s, SymbolKind.pi);
      case 'ans':
        return (s) => insertSymbol(s, SymbolKind.ans);
    }
    final builtin = Builtins.lookupTyped(run);
    if (builtin == null || builtin.kind != BuiltinKind.function) return null;
    return (s) => insertFunc(s, builtin.ref);
  }

  /// Inserts `×10ⁿ` after the number to the left of the cursor.
  ///
  /// Rejected if there is no digit sequence to the left of the cursor
  /// (the parser requires a number before `×10ⁿ`). The cursor is in the
  /// exponent.
  static (EditorState, EditFeedback) insertSciExp(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    if (index == 0) return (s, EditFeedback.rejected);
    final left = row[index - 1];
    if (left is! CharNode || !_isDigitOrSeparator(left.char)) {
      return (s, EditFeedback.rejected);
    }
    final nodes = [...row.nodes]..insert(index, const SciExpNode());
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
      ),
    );
  }

  /// Inserts a value chip at the cursor position.
  static (EditorState, EditFeedback) insertValueChip(
    EditorState s,
    Value v, {
    String? sourceId,
  }) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final nodes = [...row.nodes]
      ..insert(
        s.cursor.index,
        ValueChipNode(value: v, sourceHistoryId: sourceId),
      );
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row, s.cursor.index + 1),
      ),
    );
  }

  /// Inserts all nodes of [row] at the cursor position (paste/examples);
  /// the cursor ends up behind them.
  static (EditorState, EditFeedback) insertRow(EditorState s, MathRow row) {
    final here = rowAt(s.root, s.cursor.row);
    if (here == null || !_indexOk(here, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final nodes = [
      ...here.nodes.sublist(0, s.cursor.index),
      ...row.nodes,
      ...here.nodes.sublist(s.cursor.index),
    ];
    return _done(
      s,
      EditorState(
        root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
        cursor: Cursor(s.cursor.row, s.cursor.index + row.length),
      ),
    );
  }

  /// Deletes according to the rules in 7.5.
  ///
  /// Marked structure → deletes it completely. Simple node on the left →
  /// deletes it. Structure on the left → enters it at the end of its last
  /// slot. Start of a slot → jumps to the end of the previous slot,
  /// dissolves the structure if the following slots are empty, or marks
  /// it.
  static (EditorState, EditFeedback) backspace(EditorState s) {
    final marked = s.markedStructure;
    if (marked != null) {
      if (marked.isRoot) {
        return _done(s, EditorState(root: s.root, cursor: s.cursor));
      }
      final parentPath = EditorPath(
        marked.steps.sublist(0, marked.steps.length - 1),
      );
      final parent = rowAt(s.root, parentPath);
      final nodeIndex = marked.steps.last.nodeIndex;
      if (parent == null || nodeIndex < 0 || nodeIndex >= parent.length) {
        return _done(s, EditorState(root: s.root, cursor: s.cursor));
      }
      final nodes = [...parent.nodes]..removeAt(nodeIndex);
      return _done(
        s,
        EditorState(
          root: _withRowAt(s.root, parentPath, MathRow(nodes)),
          cursor: Cursor(parentPath, nodeIndex),
        ),
      );
    }
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    if (index > 0) {
      final left = row[index - 1];
      if (left.slots.isEmpty) {
        final nodes = [...row.nodes]..removeAt(index - 1);
        return _done(
          s,
          EditorState(
            root: _withRowAt(s.root, s.cursor.row, MathRow(nodes)),
            cursor: Cursor(s.cursor.row, index - 1),
          ),
        );
      }
      final lastSlot = left.slots.length - 1;
      return _done(
        s,
        EditorState(
          root: s.root,
          cursor: Cursor(
            s.cursor.row.child(PathStep(index - 1, lastSlot)),
            left.slots[lastSlot].length,
          ),
        ),
      );
    }
    if (s.cursor.row.isRoot) return (s, EditFeedback.rejected);
    final steps = s.cursor.row.steps;
    final parentPath = EditorPath(steps.sublist(0, steps.length - 1));
    final parent = rowAt(s.root, parentPath);
    final step = steps.last;
    if (parent == null ||
        step.nodeIndex < 0 ||
        step.nodeIndex >= parent.length) {
      return (s, EditFeedback.rejected);
    }
    final node = parent[step.nodeIndex];
    if (step.slotIndex < 0 || step.slotIndex >= node.slots.length) {
      return (s, EditFeedback.rejected);
    }
    if (step.slotIndex > 0) {
      final prev = node.slots[step.slotIndex - 1];
      return _done(
        s,
        EditorState(
          root: s.root,
          cursor: Cursor(
            parentPath.child(PathStep(step.nodeIndex, step.slotIndex - 1)),
            prev.length,
          ),
        ),
      );
    }
    final othersEmpty = node.slots.skip(1).every((r) => r.isEmpty);
    if (othersEmpty) {
      final content = node.slots[0].nodes;
      final nodes = [
        ...parent.nodes.sublist(0, step.nodeIndex),
        ...content,
        ...parent.nodes.sublist(step.nodeIndex + 1),
      ];
      return _done(
        s,
        EditorState(
          root: _withRowAt(s.root, parentPath, MathRow(nodes)),
          cursor: Cursor(parentPath, step.nodeIndex),
        ),
      );
    }
    return _done(
      s,
      EditorState(
        root: s.root,
        cursor: s.cursor,
        markedStructure: s.cursor.row,
      ),
    );
  }

  /// Moves the cursor one step to the left (7.4).
  ///
  /// The traversal follows reading order and is the exact inverse of
  /// [moveRight].
  static (EditorState, EditFeedback) moveLeft(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    if (index > 0) {
      final left = row[index - 1];
      if (left.slots.isNotEmpty) {
        final lastSlot = left.slots.length - 1;
        return _done(
          s,
          EditorState(
            root: s.root,
            cursor: Cursor(
              s.cursor.row.child(PathStep(index - 1, lastSlot)),
              left.slots[lastSlot].length,
            ),
          ),
        );
      }
      return _done(
        s,
        EditorState(root: s.root, cursor: Cursor(s.cursor.row, index - 1)),
      );
    }
    if (s.cursor.row.isRoot) return (s, EditFeedback.rejected);
    final steps = s.cursor.row.steps;
    final parentPath = EditorPath(steps.sublist(0, steps.length - 1));
    final parent = rowAt(s.root, parentPath);
    final step = steps.last;
    if (parent == null ||
        step.nodeIndex < 0 ||
        step.nodeIndex >= parent.length) {
      return (s, EditFeedback.rejected);
    }
    final node = parent[step.nodeIndex];
    if (step.slotIndex < 0 || step.slotIndex >= node.slots.length) {
      return (s, EditFeedback.rejected);
    }
    if (step.slotIndex > 0) {
      final prev = node.slots[step.slotIndex - 1];
      return _done(
        s,
        EditorState(
          root: s.root,
          cursor: Cursor(
            parentPath.child(PathStep(step.nodeIndex, step.slotIndex - 1)),
            prev.length,
          ),
        ),
      );
    }
    return _done(
      s,
      EditorState(root: s.root, cursor: Cursor(parentPath, step.nodeIndex)),
    );
  }

  /// Moves the cursor one step to the right (7.4).
  ///
  /// Before a structure it goes to the start of its first slot, at the
  /// end of a slot to the start of the next slot or behind the structure.
  static (EditorState, EditFeedback) moveRight(EditorState s) {
    final row = rowAt(s.root, s.cursor.row);
    if (row == null || !_indexOk(row, s.cursor.index)) {
      return (s, EditFeedback.rejected);
    }
    final index = s.cursor.index;
    if (index < row.length) {
      final right = row[index];
      if (right.slots.isNotEmpty) {
        return _done(
          s,
          EditorState(
            root: s.root,
            cursor: Cursor(s.cursor.row.child(PathStep(index, 0)), 0),
          ),
        );
      }
      return _done(
        s,
        EditorState(root: s.root, cursor: Cursor(s.cursor.row, index + 1)),
      );
    }
    if (s.cursor.row.isRoot) return (s, EditFeedback.rejected);
    final steps = s.cursor.row.steps;
    final parentPath = EditorPath(steps.sublist(0, steps.length - 1));
    final parent = rowAt(s.root, parentPath);
    final step = steps.last;
    if (parent == null ||
        step.nodeIndex < 0 ||
        step.nodeIndex >= parent.length) {
      return (s, EditFeedback.rejected);
    }
    final node = parent[step.nodeIndex];
    if (step.slotIndex < 0 || step.slotIndex >= node.slots.length) {
      return (s, EditFeedback.rejected);
    }
    if (step.slotIndex + 1 < node.slots.length) {
      return _done(
        s,
        EditorState(
          root: s.root,
          cursor: Cursor(
            parentPath.child(PathStep(step.nodeIndex, step.slotIndex + 1)),
            0,
          ),
        ),
      );
    }
    return _done(
      s,
      EditorState(root: s.root, cursor: Cursor(parentPath, step.nodeIndex + 1)),
    );
  }

  /// Sets the cursor to [c]; invalid positions are rejected.
  static (EditorState, EditFeedback) setCursor(EditorState s, Cursor c) {
    final row = rowAt(s.root, c.row);
    if (row == null || !_indexOk(row, c.index)) {
      return (s, EditFeedback.rejected);
    }
    return _done(s, EditorState(root: s.root, cursor: c));
  }

  /// Clears the input (AC); the history is untouched.
  static (EditorState, EditFeedback) clear(EditorState s) {
    return _done(s, EditorState.empty());
  }

  /// Attaches feedback to [next]: `rejected` for an unchanged state.
  static (EditorState, EditFeedback) _done(EditorState s, EditorState next) =>
      (next, next == s ? EditFeedback.rejected : EditFeedback.ok);

  /// Resolves [path] against [root] (`null` for an invalid path).
  ///
  /// For error cursors and re-checking hit tests in the app (M4).
  static MathRow? rowAt(MathRow root, EditorPath path) {
    var row = root;
    for (final step in path.steps) {
      if (step.nodeIndex < 0 || step.nodeIndex >= row.length) return null;
      final slots = row[step.nodeIndex].slots;
      if (step.slotIndex < 0 || step.slotIndex >= slots.length) return null;
      row = slots[step.slotIndex];
    }
    return row;
  }

  /// Replaces the row at [path] with [row] (copy-on-write).
  ///
  /// Assumes a valid path.
  static MathRow _withRowAt(MathRow root, EditorPath path, MathRow row) {
    if (path.isRoot) return row;
    final step = path.steps.first;
    final node = root[step.nodeIndex];
    final replaced = node.withSlot(
      step.slotIndex,
      _withRowAt(
        node.slots[step.slotIndex],
        EditorPath(path.steps.sublist(1)),
        row,
      ),
    );
    return MathRow([
      ...root.nodes.sublist(0, step.nodeIndex),
      replaced,
      ...root.nodes.sublist(step.nodeIndex + 1),
    ]);
  }

  /// Start of the operand to the left of [index]: the longest node
  /// sequence up to the next operator `+ − × ÷ ≔` or the start of the
  /// row ([index] itself if there is none).
  static int _operandStart(MathRow row, int index) {
    var start = index;
    while (start > 0 && !_isSeparator(row[start - 1])) {
      start--;
    }
    return start;
  }

  /// `true` if [index] is a valid cursor position in [row].
  static bool _indexOk(MathRow row, int index) =>
      index >= 0 && index <= row.length;

  /// `true` for separators of the smart fraction operand: `+ − × ÷ ≔`.
  static bool _isSeparator(MathNode node) =>
      node is CharNode && _isOperator(node.char) ||
      node is SymbolNode && node.kind == SymbolKind.assign;

  /// `true` for operator characters `+ − × ÷`.
  static bool _isOperator(String c) => isOperatorChar(c);

  /// `true` for single lowercase letters.
  static bool _isLower(String c) => isLowerChar(c);

  /// `true` for digits.
  static bool _isDigit(String c) => isDigitChar(c);

  /// `true` for digits and decimal separators.
  static bool _isDigitOrSeparator(String c) => isDigitOrSeparatorChar(c);

  /// `true` for all characters that can be entered via [insertChar].
  static bool _isInsertableChar(String c) =>
      _isDigitOrSeparator(c) || _isOperator(c) || _isLower(c);

  /// `true` if the digit sequence around [index] (left and right)
  /// already contains a decimal separator (`1|.5` + `,` would otherwise
  /// be `1,.5`).
  static bool _runHasSeparator(MathRow row, int index) {
    var i = index - 1;
    while (i >= 0) {
      final node = row[i];
      if (node is! CharNode) break;
      if (node.char == '.' || node.char == ',') return true;
      if (!_isDigit(node.char)) break;
      i--;
    }
    for (var j = index; j < row.length; j++) {
      final node = row[j];
      if (node is! CharNode) return false;
      if (node.char == '.' || node.char == ',') return true;
      if (!_isDigit(node.char)) return false;
    }
    return false;
  }
}
