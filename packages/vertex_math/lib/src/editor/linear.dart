import '../foundation/chars.dart';
import '../foundation/errors.dart';
import '../foundation/function_ref.dart';
import '../foundation/result.dart';
import '../number/value.dart';
import '../syntax/ast.dart';
import '../syntax/builtins.dart';
import '../syntax/lexer.dart';
import '../syntax/parser.dart';
import 'base_literal.dart';
import 'nodes.dart';
import 'tokenize.dart';

/// Canonical linear text of an editor row (A.3, copy/share).
///
/// Fractions become `(a)/(b)` (atomic operands without parentheses),
/// powers `a^2` or `a^(n)`, roots `sqrt(a)`/`root(n, a)`, absolute
/// values `abs(a)`, `×10ⁿ` with an integer exponent becomes `E`
/// notation. The decimal separator is `.`, arguments are separated by
/// `, `, definitions are written `a := …`/`f(x) := …`. Base literals
/// (`0b…`/`0o…`/`0x…`) are kept as source text.
///
/// The result preserves meaning: `fromLinear` + parser yield the same
/// AST as the direct route via [tokenizeRow]. Rows without a linear
/// meaning (double decimal separator, `×10ⁿ` without a number in front,
/// leading power, unknown characters) result in [UnexpectedToken].
///
/// [userFunctions] are the names `fromLinear` will read as functions:
/// the letter `f` before a parenthesis is then written `(f)(…)`, so the
/// product is not read as the call `f(…)`.
Result<String, MathError> toLinear(
  MathRow row, {
  Set<String> userFunctions = const {},
}) {
  try {
    return Ok(_emitRow(row, userFunctions));
  } on _LinearError catch (e) {
    return Err(e.error);
  }
}

/// Signals a row without a linear meaning (control flow, converted into
/// a [MathError] at once).
class _LinearError implements Exception {
  _LinearError(this.error);

  /// The error.
  final MathError error;
}

/// Maximum number of tokens [fromLinear] accepts (bounds the length of
/// the pasted row).
const int maxLinearTokens = 2000;

/// Maximum slot nesting of a row built from an expression.
///
/// Every slot costs the parser two of its [Parser.maxDepth] levels, so
/// a row nested deeper could not be evaluated.
const int maxRowNesting = Parser.maxDepth ~/ 2 - 1;

/// Parses linear text into an editor tree (paste, A.3).
///
/// `/` becomes a [FractionNode] (parentheses around the operands are
/// dropped), `^` a [SupNode], `sqrt` a [RootNode]. [userFunctions]
/// decides about `f(` as in the parser (call vs. multiplication).
/// Errors from lexer and parser are passed through; in particular,
/// incomplete text (e.g. `sin()`) is rejected. Text that is too long
/// ([LinearLexer.maxLength] characters, [maxLinearTokens] tokens) is
/// rejected as [InputTooLong], text that nests too deeply
/// ([maxRowNesting]) as [RecursionTooDeep]; the function never throws.
Result<MathRow, MathError> fromLinear(
  String linear, {
  Set<String> userFunctions = const {},
}) => LinearLexer.tokenize(linear).flatMap((tokens) {
  if (tokens.length > maxLinearTokens) return const Err(InputTooLong());
  return Parser.parse(
    tokens,
    userFunctions: userFunctions,
  ).flatMap(statementToRow);
});

/// Converts a statement into an editor row (preserving precedence).
///
/// [RecursionTooDeep] if the row would nest deeper than [maxRowNesting].
Result<MathRow, MathError> statementToRow(Statement statement) => _guarded(
  () => switch (statement) {
    ExprStatement(:final expr) => MathRow(_emit(expr, 0)),
    VarDefinition(:final name, :final body) => MathRow([
      CharNode(name),
      const SymbolNode(SymbolKind.assign),
      ..._emit(body, 0),
    ]),
    FuncDefinition(:final name, :final param, :final body) => MathRow([
      FuncNode(
        function: UserFunctionRef(name),
        args: [
          MathRow([for (final c in param.split('')) CharNode(c)]),
        ],
      ),
      const SymbolNode(SymbolKind.assign),
      ..._emit(body, 0),
    ]),
  },
);

/// Converts an expression into an editor row (preserving precedence).
///
/// Explicit division always becomes a [FractionNode], `^` a [SupNode],
/// roots a [RootNode]; implicit multiplication stays implicit.
/// Parentheses appear exactly where the row would otherwise parse
/// differently. [RecursionTooDeep] if the row would nest deeper than
/// [maxRowNesting].
Result<MathRow, MathError> astToRow(Expr expr) =>
    _guarded(() => MathRow(_emit(expr, 0)));

/// Signals a row nested beyond [maxRowNesting] (control flow, converted
/// into a [MathError] at once).
class _TooDeep implements Exception {
  const _TooDeep();
}

Result<MathRow, MathError> _guarded(MathRow Function() build) {
  try {
    return Ok(build());
  } on _TooDeep {
    return const Err(RecursionTooDeep());
  }
}

/// Emits [root] as the nodes of a row at slot nesting [depth] (a new,
/// growable list).
///
/// Only a slot (parentheses, fraction, exponent, root, argument) is
/// emitted recursively. A chain whose left operand continues the same
/// row (`a+b+c`, `x!!`, `2xy`) is walked in a loop, so a long flat
/// expression is not deep nesting.
List<MathNode> _emit(Expr root, int depth) {
  if (depth > maxRowNesting) throw const _TooDeep();
  final chain = <Expr>[];
  var current = root;
  List<MathNode> row;
  while (true) {
    final left = _leftOperand(current);
    if (left == null) {
      row = _emitHead(current, depth);
      break;
    }
    chain.add(current);
    if (_leftNeedsParen(current, left)) {
      row = _paren(left, true, depth);
      break;
    }
    current = left;
  }
  for (var i = chain.length - 1; i >= 0; i--) {
    _appendRight(row, chain[i], depth);
  }
  return row;
}

/// Left operand of [e] if it starts the row of [e] (binary operators
/// except the fraction, postfix operators, percent forms), else `null`.
Expr? _leftOperand(Expr e) => switch (e) {
  Binary(op: BinaryOp.div, implicit: false) => null,
  Binary(:final left) => left,
  Postfix(:final operand) => operand,
  PercentOf(:final base) => base,
  _ => null,
};

/// `true` if the [left] operand of [e] needs parentheses.
bool _leftNeedsParen(Expr e, Expr left) => switch (e) {
  Binary(op: BinaryOp.pow) => _needsParenPowBase(left),
  Binary(implicit: true) => _needsParenImplicitLeft(left),
  Binary(op: BinaryOp.add || BinaryOp.sub) => false,
  Binary() => _bp(left) < 20,
  Postfix() => _needsParenPostfixOperand(left),
  _ => false,
};

/// Appends the rest of [e] to [row], which holds the left operand of
/// [e] (in place: a chain grows one row instead of copying it per
/// link).
void _appendRight(List<MathNode> row, Expr e, int depth) {
  switch (e) {
    case Binary(op: BinaryOp.pow, :final right):
      row.add(SupNode(exponent: MathRow(_emit(right, depth + 1))));
    case Binary(implicit: true, :final right):
      var rRow = _paren(right, _needsParenImplicitRight(right), depth);
      if (_endsDigitChar(row) && _startsDigitChar(rRow)) {
        // Digits would merge into one number (`5(8%)`).
        rRow = [ParenNode(content: MathRow(rRow))];
      }
      _guardBaseLiteralSeam(row, rRow);
      row.addAll(rRow);
    case Binary(op: (BinaryOp.add || BinaryOp.sub) && final op, :final right):
      row
        ..add(CharNode(op == BinaryOp.add ? '+' : '−'))
        ..addAll(_paren(right, _needsParenAddRight(right), depth));
    case Binary(:final right):
      row
        ..add(const CharNode('×'))
        ..addAll(_paren(right, _needsParenMulRight(right), depth));
    case Postfix(:final op):
      row.add(
        SymbolNode(switch (op) {
          PostfixOp.factorial => SymbolKind.factorial,
          PostfixOp.percent => SymbolKind.percent,
          PostfixOp.degree => SymbolKind.degree,
        }),
      );
    case PercentOf(:final op, :final percent):
      row
        ..add(CharNode(op == BinaryOp.add ? '+' : '−'))
        ..addAll(_paren(percent, _needsParenPercentValue(percent), depth))
        ..add(const SymbolNode(SymbolKind.percent));
    default:
      throw StateError('Not a chain node: $e');
  }
}

/// Emits an expression that does not continue a left operand.
List<MathNode> _emitHead(Expr e, int depth) {
  switch (e) {
    // E notation keeps its mantissa and power of ten (`6.022e23`
    // would otherwise expand into 24 digits, `1e5000` into 5001).
    case NumberLit(:final sci?):
      return [
        ..._numberRow(sci.mantissa).nodes,
        SciExpNode(
          exponent: MathRow(_chars('${sci.exponent}'.replaceFirst('-', '−'))),
        ),
      ];
    case NumberLit(:final value):
      return [..._numberRow(value).nodes];
    case ConstRef(:final c):
      return [SymbolNode(c == MathConst.pi ? SymbolKind.pi : SymbolKind.e)];
    case VarRef(:final name):
      return [CharNode(name)];
    case AnsRef():
      return [const SymbolNode(SymbolKind.ans)];
    case ValueLit(:final value):
      return [ValueChipNode(value: value)];
    case Unary():
      // A run of signs stays in the row (`−−x`).
      final signs = <MathNode>[];
      Expr operand = e;
      while (operand is Unary) {
        signs.add(const CharNode('−'));
        operand = operand.operand;
      }
      return [
        ...signs,
        ..._paren(operand, _needsParenUnaryOperand(operand), depth),
      ];
    case Binary(:final left, :final right):
      // Explicit division always becomes a 2D fraction (slots group).
      return [
        FractionNode(
          numerator: MathRow(_emit(left, depth + 1)),
          denominator: MathRow(_emit(right, depth + 1)),
        ),
      ];
    case Call(:final function, :final args):
      MathRow slot(Expr arg) => MathRow(_emit(arg, depth + 1));
      if (function == const BuiltinRef('abs') && args.length == 1) {
        return [AbsNode(content: slot(args[0]))];
      }
      if (function == const BuiltinRef('log_base') && args.length == 2) {
        return [
          FuncNode(
            function: function,
            base: slot(args[0]),
            args: [slot(args[1])],
          ),
        ];
      }
      return [
        FuncNode(function: function, args: [for (final a in args) slot(a)]),
      ];
    case RootExpr(:final index, :final radicand):
      return [
        RootNode(
          index: index == null ? null : MathRow(_emit(index, depth + 1)),
          radicand: MathRow(_emit(radicand, depth + 1)),
        ),
      ];
    case Postfix() || PercentOf():
      throw StateError('Chain node: $e');
  }
}

/// [e] in parentheses (a slot one level deeper) if [paren], otherwise
/// in the same row.
List<MathNode> _paren(Expr e, bool paren, int depth) => paren
    ? [ParenNode(content: MathRow(_emit(e, depth + 1)))]
    : _emit(e, depth);

/// Guards the seam of an implicit product of [left] and [right].
///
/// A zero at the end of [left] followed by `b`/`o`/`x` and a hex digit
/// would read as a base literal (`0·x·d` → `0xd`); the zero in [left]
/// is then parenthesized.
void _guardBaseLiteralSeam(List<MathNode> left, List<MathNode> right) {
  // The zero is one of the last two nodes of [left]; the node before it
  // decides whether a literal can start there.
  final from = left.length > 3 ? left.length - 3 : 0;
  final seam = MathRow([...left.sublist(from), ...right]);
  for (var k = left.length - 1; k >= 0 && k >= left.length - 2; k--) {
    if (!isBaseLiteralStart(seam, k - from)) continue;
    if (scanBaseLiteral(seam, k - from) case Ok(value: null)) continue;
    left[k] = const ParenNode(content: MathRow([CharNode('0')]));
    break;
  }
}

/// Binding strength for parenthesis decisions (A.1).
int _bp(Expr e) => switch (e) {
  NumberLit() ||
  ConstRef() ||
  VarRef() ||
  AnsRef() ||
  ValueLit() ||
  Call() ||
  RootExpr() => 60,
  Postfix() => 50,
  Binary(:final op, :final implicit) => switch (op) {
    BinaryOp.add || BinaryOp.sub => 10,
    BinaryOp.mul || BinaryOp.div => implicit ? 40 : 20,
    BinaryOp.pow => 50,
  },
  Unary() => 30,
  PercentOf() => 10,
};

/// Parentheses around the operand of unary `−`, except for units,
/// implicit multiplication and powers (`−2x = −(2x)`, `−x² = −(x²)`).
bool _needsParenUnaryOperand(Expr o) =>
    o is PercentOf || (o is Binary && o.op != BinaryOp.pow);

/// Parentheses around the right side of `+`/`−` for `+`/`−` and
/// percent: a bare `b%` there would be the percent form `a + b%`.
bool _needsParenAddRight(Expr r) =>
    r is PercentOf ||
    (r is Postfix && r.op == PostfixOp.percent) ||
    (r is Binary && (r.op == BinaryOp.add || r.op == BinaryOp.sub));

/// Parentheses around the right side of `×` (division renders as a
/// fraction unit).
bool _needsParenMulRight(Expr r) =>
    r is PercentOf ||
    (r is Binary &&
        r.op != BinaryOp.pow &&
        !(r.op == BinaryOp.div && !r.implicit));

/// Parentheses around the operand of `!`/`%`/`°` (except fraction units).
bool _needsParenPostfixOperand(Expr o) =>
    _bp(o) < 50 && !(o is Binary && o.op == BinaryOp.div && !o.implicit);

/// Parentheses around the percent value (except powers and fraction units).
bool _needsParenPercentValue(Expr p) =>
    p is PercentOf ||
    (p is Binary &&
        p.op != BinaryOp.pow &&
        !(p.op == BinaryOp.div && !p.implicit));

/// Parentheses around the power base (except units, powers, fractions).
bool _needsParenPowBase(Expr b) =>
    b is Unary ||
    b is PercentOf ||
    (b is Binary &&
        b.op != BinaryOp.pow &&
        !(b.op == BinaryOp.div && !b.implicit));

/// Parentheses around the left side of implicit multiplication.
bool _needsParenImplicitLeft(Expr l) =>
    l is Unary ||
    l is PercentOf ||
    (l is Binary &&
        !l.implicit &&
        l.op != BinaryOp.pow &&
        l.op != BinaryOp.div);

/// Parentheses around the right side of implicit multiplication
/// (always for numbers: `2(3)`, otherwise digits would merge).
bool _needsParenImplicitRight(Expr r) =>
    r is NumberLit ||
    r is Unary ||
    r is PercentOf ||
    (r is Binary && r.op != BinaryOp.pow && r.op != BinaryOp.div);

/// `true` if [row] ends with a digit.
bool _endsDigitChar(List<MathNode> row) =>
    row.isNotEmpty &&
    row.last is CharNode &&
    isDigitChar((row.last as CharNode).char);

/// `true` if [row] starts with a digit.
bool _startsDigitChar(List<MathNode> row) =>
    row.isNotEmpty &&
    row.first is CharNode &&
    isDigitChar((row.first as CharNode).char);

/// Digit row of a number literal (including non-integer finite decimals).
///
/// Non-terminating values (only possible when hand-built, never from
/// the lexer) are represented as an exact fraction.
MathRow _numberRow(RationalValue v) {
  final negative = v.num.isNegative;
  final n = v.num.abs();
  final d = v.den;
  final intPart = n ~/ d;
  var rem = n % d;
  final buf = StringBuffer(intPart.toString());
  if (rem != BigInt.zero) {
    buf.write('.');
    var guard = 0;
    while (rem != BigInt.zero && guard < 2000) {
      rem *= BigInt.from(10);
      buf.write((rem ~/ d).toString());
      rem %= d;
      guard++;
    }
    if (rem != BigInt.zero) {
      return MathRow([
        FractionNode(
          numerator: MathRow(_chars('${negative ? '−' : ''}$n')),
          denominator: MathRow(_chars('$d')),
        ),
      ]);
    }
  }
  return MathRow(_chars('${negative ? '−' : ''}$buf'));
}

List<MathNode> _chars(String text) => [
  for (final c in text.split('')) CharNode(c),
];

// ---------------------------------------------------------------------------
// toLinear
// ---------------------------------------------------------------------------

/// Segment kinds for binding decisions: numbers (decimal, base literal,
/// with an `E` suffix), `*10^(…)` forms, `^` folds, explicit operators/assignment
/// and operands (everything else).
enum _SegKind {
  numberPlain,
  numberBase,
  numberSci,
  sciStar,
  power,
  opExplicit,
  operand,
}

String _emitRow(MathRow row, Set<String> fns) =>
    _emitSegments(row, fns).map((s) => s.$1).join();

/// `true` if [segments] form exactly one operand, possibly signed: what
/// the linear `^` takes as an exponent without parentheses.
bool _isSingleOperand(List<(String, _SegKind)> segments) {
  var i = 0;
  while (i < segments.length &&
      segments[i].$2 == _SegKind.opExplicit &&
      (segments[i].$1 == '+' || segments[i].$1 == '-')) {
    i++;
  }
  return i == segments.length - 1 && segments[i].$2 != _SegKind.opExplicit;
}

List<(String, _SegKind)> _emitSegments(MathRow row, Set<String> fns) {
  if (isDefinitionHead(row)) {
    final body = _emitRow(MathRow(row.nodes.sublist(2)), fns);
    return [('${definitionHeadName(row)}(x) := $body', _SegKind.opExplicit)];
  }
  final out = <(String, _SegKind)>[];
  var i = 0;
  while (i < row.length) {
    final node = row[i];
    if (node is CharNode && node.char == '0' && isBaseLiteralStart(row, i)) {
      // A base literal stays one segment (`0xaf`, not `0x a f`).
      final lit = switch (scanBaseLiteral(row, i)) {
        Ok(:final value) => value,
        Err(:final error) => throw _LinearError(UnexpectedToken(found: error)),
      };
      if (lit != null) {
        var text = lit.text;
        i = lit.end;
        _wrapLastForImplicit(out);
        if (_endsNumberish(out) && _startsNumberish(text)) text = '($text)';
        out.add((text, _SegKind.numberBase));
        continue;
      }
    }
    if (node is CharNode && isDigitOrSeparatorChar(node.char)) {
      final run = _emitNumberRun(row, i);
      var text = run.$1;
      i = run.$2;
      if (out.isNotEmpty && out.last.$2 == _SegKind.numberBase) {
        // A number directly after a base literal (`0o4.`) is an error
        // in the row; parenthesizing it would turn it into a product.
        throw _LinearError(UnexpectedToken(found: text));
      }
      final loneSeparator = !_hasDigit(text);
      if (loneSeparator) text = '0'; // A lone separator counts as 0.
      _wrapLastForImplicit(out);
      if (_endsNumberish(out) && _startsNumberish(text) ||
          loneSeparator && (out.isNotEmpty || _startsBasePrefix(row, i))) {
        // Digits do not merge; the `0` of a lone separator would form a
        // base literal next to `x` (`.x5`, `0x.`).
        text = '($text)';
      }
      out.add((text, _SegKind.numberPlain));
      continue;
    }
    if (node is SciExpNode) {
      // Only after a pure number (the parser requires a number before ×10ⁿ).
      if (out.isEmpty ||
          (out.last.$2 != _SegKind.numberPlain &&
              out.last.$2 != _SegKind.numberBase)) {
        throw _LinearError(const UnexpectedToken(found: '×10ⁿ'));
      }
      final expText = _emitRow(node.exponent, fns);
      final last = out.removeLast();
      // Parenthesized mantissa (`6(1)` after a chip): pull the suffix
      // into the parentheses, the lexer rejects `(1)E6`.
      final wrapped = last.$1.startsWith('(') && last.$1.endsWith(')');
      var mantissa = wrapped
          ? last.$1.substring(1, last.$1.length - 1)
          : last.$1;
      if (last.$2 == _SegKind.numberBase) {
        // `0x2E9` would be the hex number 2e9: write the mantissa in
        // decimal, as the parser folds it.
        mantissa = _baseLiteralDecimal(mantissa);
      }
      final e = _expIntValue(node.exponent);
      if (e != null && e.abs() <= BigInt.from(999999)) {
        // Fold like the parser (canonical digits).
        out.add((
          wrapped ? '(${mantissa}E$e)' : '${mantissa}E$e',
          _SegKind.numberSci,
        ));
      } else if (e != null && e.bitLength <= 20) {
        // 999999 < |e| ≤ 2^20: the parser folds, but the lexer clamps
        // `E` exponents, and no linear text can express that.
        throw _LinearError(const UnexpectedToken(found: '×10ⁿ'));
      } else {
        var star = '$mantissa*10^($expText)';
        // Otherwise the mantissa would bind to the left (`y(7*10^(e))`).
        if (wrapped || _needsLeadParens(out)) star = '($star)';
        out.add((star, _SegKind.sciStar));
      }
      i++;
      continue;
    }
    if (node is SupNode) {
      if (out.isEmpty) {
        throw _LinearError(const UnexpectedToken(found: '^'));
      }
      final expSegments = _emitSegments(node.exponent, fns);
      final expText = expSegments.map((s) => s.$1).join();
      final last = out.removeLast();
      // The base needs parentheses like a denominator; `^` chains also
      // because linear `^` is right-associative (`(x^2)^3`).
      final base =
          last.$2 == _SegKind.power || _needsGroupParens(last.$1, mulDiv: true)
          ? '(${last.$1})'
          : last.$1;
      // The linear exponent is a single operand: an implicit product
      // needs parentheses as well (`x^(2y)`).
      final needsParens =
          !_isSingleOperand(expSegments) ||
          _needsGroupParens(expText, mulDiv: true);
      out.add((
        needsParens ? '$base^($expText)' : '$base^$expText',
        _SegKind.power,
      ));
      i++;
      continue;
    }
    var t = _emitNode(node, fns);
    final kind = _isOpOrAssign(node) ? _SegKind.opExplicit : _SegKind.operand;
    if (kind == _SegKind.operand && !_isPostfixSymbol(node)) {
      // Implicit continuation: parenthesize a dirty preceding segment.
      _wrapLastForImplicit(out);
    }
    if (t.isNotEmpty && isLowerChar(t[0]) && _endsLower(out)) {
      // Break up letter runs (`sin` → `s i n`, `a sin(` instead of
      // `asin(`) so the lexer does not recognize function names.
      t = ' $t';
    }
    if (_isEulerE(node) && _endsNumberish(out)) {
      // `e` after a digit would break into E notation (`6e1` = 60 instead
      // of 6·e·1).
      t = ' $t';
    }
    final afterBase = out.isNotEmpty && out.last.$2 == _SegKind.numberBase;
    if (afterBase &&
        out.last.$1.contains('0x') &&
        t.isNotEmpty &&
        isLowerChar(t[0]) &&
        isDigitOfBase(t[0], 16)) {
      // The lexer would read `a`–`f` as further digits of a hex literal
      // (`0x15 f(2)`, `0x15 e`).
      t = ' $t';
    }
    if (t == '*' && out.isNotEmpty && out.last.$1.endsWith('*')) {
      // The lexer folds `**` into a power, so separate them (`a* *4`).
      t = ' $t';
    }
    if (node is ValueChipNode &&
        ((_endsNumberish(out) || afterBase || _endsBasePrefix(out)) &&
                _startsNumberish(t) ||
            t == '0' && _startsBasePrefix(row, i + 1))) {
      // Digits do not merge, and neither do they continue a base prefix
      // (`0·b·1` is not `0b1`); `0` before `b1` would become one.
      t = '($t)';
    }
    if (_isPostfixSymbol(node) && out.isNotEmpty) {
      // Otherwise the postfix would bind into `^`/the denominator
      // (`(x^2)%`, `(a/b)!`).
      final last = out.removeLast();
      final base =
          last.$2 != _SegKind.opExplicit &&
              (last.$2 == _SegKind.power ||
                  _needsGroupParens(last.$1, mulDiv: true))
          ? '(${last.$1})'
          : last.$1;
      if (last.$2 != _SegKind.opExplicit) {
        // The postfix belongs to the operand so `^`/implicit continuation
        // take it along (`3!²x` → `(3!^2)x`, not `3(!^2)x`).
        out.add(('$base$t', _SegKind.operand));
        i++;
        continue;
      }
      out.add((base, _SegKind.operand));
    }
    if (node is FractionNode && _needsLeadParens(out)) {
      t = '($t)';
    }
    out.add((t, kind));
    i++;
  }
  _guardFunctionNames(out, fns);
  return out;
}

/// Parenthesizes a letter in [fns] that stands directly before a
/// parenthesis: as text, `f(…)` would be a call of the function `f`.
///
/// From right to left, because `(f)` is itself a parenthesis for the
/// letter before it.
void _guardFunctionNames(List<(String, _SegKind)> out, Set<String> fns) {
  if (fns.isEmpty) return;
  for (var k = out.length - 2; k >= 0; k--) {
    final (text, kind) = out[k];
    final name = text.trimLeft();
    if (kind != _SegKind.operand || !fns.contains(name)) continue;
    if (!out[k + 1].$1.trimLeft().startsWith('(')) continue;
    out[k] = ('${text.substring(0, text.length - name.length)}($name)', kind);
  }
}

/// Decimal digits of the base literal [text] (`0x1f` → `31`).
String _baseLiteralDecimal(String text) =>
    BigInt.parse(text.substring(2), radix: baseOfPrefix(text[1])!).toString();

bool _endsNumberish(List<(String, _SegKind)> out) {
  if (out.isEmpty) return false;
  final last = out.last.$1;
  if (last.isEmpty) return false;
  final c = last[last.length - 1];
  return isDigitChar(c) || c == '.';
}

bool _startsNumberish(String text) =>
    text.isNotEmpty && (isDigitChar(text[0]) || text[0] == '.');

/// `true` if [out] ends with a lone `0` and a prefix letter (`0b`, `0o`,
/// `0x` as a product): digits after it would be read as a base literal.
bool _endsBasePrefix(List<(String, _SegKind)> out) =>
    out.length >= 2 &&
    out[out.length - 2].$1 == '0' &&
    baseOfPrefix(out.last.$1) != null;

/// `true` if there is a letter at [i] that could form a base prefix
/// after `0` (`b`, `o`, `x`).
bool _startsBasePrefix(MathRow row, int i) {
  if (i >= row.length) return false;
  final node = row[i];
  return node is CharNode &&
      (node.char == 'b' || node.char == 'o' || node.char == 'x');
}

bool _hasDigit(String text) {
  for (var k = 0; k < text.length; k++) {
    if (isDigitChar(text[k])) return true;
  }
  return false;
}

bool _endsLower(List<(String, _SegKind)> out) {
  if (out.isEmpty) return false;
  final last = out.last.$1;
  return last.isNotEmpty && isLowerChar(last[last.length - 1]);
}

/// `true` for `e` as a character or symbol (both linearize to `e`).
bool _isEulerE(MathNode node) =>
    node is CharNode && node.char == 'e' ||
    node is SymbolNode && node.kind == SymbolKind.e;

/// `true` for operator characters and `≔` (explicit continuation).
bool _isOpOrAssign(MathNode node) =>
    node is CharNode && isOperatorChar(node.char) ||
    node is SymbolNode && node.kind == SymbolKind.assign;

/// Parenthesizes the last segment if an implicit continuation would
/// otherwise bind into its operators (`(a/b)x`, `(a+b)(c)`).
/// `^` texts always: the linear exponent is greedy (`(x^2)(y)`).
void _wrapLastForImplicit(List<(String, _SegKind)> out) {
  if (out.isEmpty) return;
  final last = out.last;
  if (last.$2 == _SegKind.opExplicit) return;
  if (last.$2 == _SegKind.power || _needsGroupParens(last.$1, mulDiv: true)) {
    out[out.length - 1] = ('(${last.$1})', _SegKind.operand);
  }
}

/// `true` for the postfix symbols `!`, `%`, `°`.
bool _isPostfixSymbol(MathNode node) =>
    node is SymbolNode &&
    (node.kind == SymbolKind.factorial ||
        node.kind == SymbolKind.percent ||
        node.kind == SymbolKind.degree);

/// `true` if a fraction or a `*10^(…)` form after [out] needs
/// parentheses: after an implicit context (number, letter, parenthesis,
/// postfix), after `*`/`/` and after a unary sign. Otherwise the
/// operator would bind to the left (`2(a/b)`, `-(a/b)`, `y(7*10^(e))`).
bool _needsLeadParens(List<(String, _SegKind)> out) {
  if (out.isEmpty) return false;
  final acc = out.map((s) => s.$1).join();
  if (acc.isEmpty) return false;
  final c = acc[acc.length - 1];
  if (isDigitChar(c) ||
      c == '.' ||
      isLowerChar(c) ||
      c == ')' ||
      c == '!' ||
      c == '%' ||
      c == '°' ||
      c == '*' ||
      c == '/') {
    return true;
  }
  if (c == '+' || c == '-') {
    if (acc.length == 1) return true;
    final p = acc[acc.length - 2];
    return p == '+' ||
        p == '-' ||
        p == '*' ||
        p == '/' ||
        p == '^' ||
        p == '(' ||
        p == ',';
  }
  return false;
}

/// Longest digit sequence from [start] as `(text, end)`; the separator
/// becomes `.`.
(String, int) _emitNumberRun(MathRow row, int start) {
  final buf = StringBuffer();
  var separators = 0;
  var j = start;
  while (j < row.length) {
    final node = row[j];
    if (node is! CharNode || !isDigitOrSeparatorChar(node.char)) break;
    if (node.char == '.' || node.char == ',') {
      separators++;
      if (separators > 1) {
        throw _LinearError(UnexpectedToken(found: node.char));
      }
      buf.write('.');
    } else {
      buf.write(node.char);
    }
    j++;
  }
  return (buf.toString(), j);
}

/// Integer value of a `×10ⁿ` exponent as the parser sees it (mirror of
/// `_sciExpInt`: literal or negated literal).
///
/// `null` if the exponent is not an integer literal; then the parser
/// resolves to `m·10^e`, and the text follows it (`*10^(…)`).
BigInt? _expIntValue(MathRow exp) {
  return switch (tokenizeRow(exp).flatMap(Parser.parse)) {
    Ok(value: ExprStatement(:final expr)) => _intOfExpr(expr),
    _ => null,
  };
}

/// Integer value of a literal (mirror of `_sciExpInt`).
BigInt? _intOfExpr(Expr e) => switch (e) {
  NumberLit(:final value) when value.isInteger => value.num,
  Unary(op: UnaryOp.neg, operand: NumberLit(:final value))
      when value.isInteger =>
    -value.num,
  _ => null,
};

/// `true` if [text] needs parentheses as a numerator (`mulDiv: false`)
/// or as a denominator/exponent: binary `+`/`−` at level 0, with
/// [mulDiv] also `*`/`/` at level 0, and `:=` at level 0 (a definition
/// in a slot stays an honest error instead of being reinterpreted).
bool _needsGroupParens(String text, {required bool mulDiv}) {
  // Empty group: `()` stays honestly incomplete (like the direct route).
  if (text.isEmpty) return true;
  // So does a group that ends in an operator (`a/(+)`): without the
  // parentheses the operator would take the text after the group.
  final end = text[text.length - 1];
  if (end == '+' || end == '-' || end == '*' || end == '/' || end == '^') {
    return true;
  }
  var depth = 0;
  for (var k = 0; k < text.length; k++) {
    final c = text[k];
    if (c == '(') {
      depth++;
    } else if (c == ')') {
      depth--;
    } else if (depth == 0) {
      if (mulDiv && (c == '*' || c == '/')) return true;
      if ((c == '+' || c == '-') && _isBinarySign(text, k)) return true;
      if (c == ':' && k + 1 < text.length && text[k + 1] == '=') return true;
    }
  }
  return false;
}

/// `true` if the sign at [k] is binary (not unary, not part of an `E`).
bool _isBinarySign(String text, int k) {
  if (k == 0) return false;
  final p = text[k - 1];
  if (p == '+' || p == '-' || p == '*' || p == '/' || p == '^') return false;
  if (p == 'E' && k >= 2) {
    final pp = text[k - 2];
    if (isDigitChar(pp) || pp == '.') return false;
  }
  return true;
}

String _emitNode(MathNode node, Set<String> fns) {
  switch (node) {
    case CharNode(:final char):
      return switch (char) {
        '+' => '+',
        '−' => '-',
        '×' => '*',
        '÷' => '/',
        _ when isLowerChar(char) => char,
        _ => throw _LinearError(UnexpectedToken(found: char)),
      };
    case SymbolNode(:final kind):
      return switch (kind) {
        SymbolKind.pi => 'pi',
        SymbolKind.e => 'e',
        SymbolKind.ans => 'ans',
        SymbolKind.assign => ' := ',
        SymbolKind.degree => '°',
        SymbolKind.percent => '%',
        SymbolKind.factorial => '!',
      };
    case FractionNode(:final whole, :final numerator, :final denominator):
      if (whole != null) {
        final negative = whole.nodes.firstOrNull == const CharNode('−');
        return _emitNode(
          ParenNode(
            content: MathRow([
              ParenNode(content: whole),
              CharNode(negative ? '−' : '+'),
              FractionNode(numerator: numerator, denominator: denominator),
            ]),
          ),
          fns,
        );
      }
      final numText = _emitRow(numerator, fns);
      final denText = _emitRow(denominator, fns);
      final numOut = _needsGroupParens(numText, mulDiv: false)
          ? '($numText)'
          : numText;
      final denOut = _needsGroupParens(denText, mulDiv: true)
          ? '($denText)'
          : denText;
      return '$numOut/$denOut';
    case SupNode():
      throw StateError('Sup is handled in the loop');
    case RootNode(index: final rootIndex, :final radicand):
      final rad = _emitRow(radicand, fns);
      if (rootIndex == null) return 'sqrt($rad)';
      return 'root(${_emitRow(rootIndex, fns)}, $rad)';
    case ParenNode(:final content):
      return '(${_emitRow(content, fns)})';
    case AbsNode(:final content):
      return 'abs(${_emitRow(content, fns)})';
    case FuncNode(:final function, :final base, :final args):
      final name = switch (function) {
        UserFunctionRef(:final name) => name,
        BuiltinRef(:final id) => Builtins.byId[id]?.linearName ?? id,
      };
      final parts = [
        if (function == const BuiltinRef('log_base') && base != null)
          _emitRow(base, fns),
        for (final arg in args) _emitRow(arg, fns),
      ];
      return '$name(${parts.join(', ')})';
    case SciExpNode():
      throw StateError('SciExp is handled in the loop');
    case ValueChipNode(:final value):
      return _chipText(value);
  }
}

/// Canonical linear text of a chip (negatives and fractions in parentheses).
String _chipText(Value value) {
  final text = switch (value) {
    RationalValue(:final num, :final den) when den == BigInt.one => '$num',
    // Fraction parenthesized: `6/1/3` would be `(6/1)/3`.
    RationalValue(:final num, :final den) => '($num/$den)',
    RealValue(:final v) => '$v',
  };
  return text.startsWith('-') ? '($text)' : text;
}
