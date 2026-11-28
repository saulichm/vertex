import '../foundation/errors.dart';
import '../foundation/function_ref.dart';
import '../foundation/path.dart';
import '../foundation/result.dart';
import '../number/rational.dart';
import '../number/value.dart';
import 'ast.dart';
import 'builtins.dart';
import 'tokens.dart';

/// Pratt parser over the token stream (concept 10.3, appendix A).
///
/// Binding strengths: additive 10, explicit multiplicative 20, unary
/// 30, implicit multiplicative 40, postfix 50.
abstract final class Parser {
  /// Maximum recursion depth (concept 10.7).
  static const int maxDepth = 256;

  /// Parses [tokens] into a statement.
  ///
  /// [userFunctions] contains the defined user functions (only relevant
  /// for linear text: `f(` is a call if `f` is defined, otherwise
  /// multiplication).
  static Result<Statement, MathError> parse(
    List<Token> tokens, {
    Set<String> userFunctions = const {},
  }) {
    if (tokens.isEmpty) return const Err(IncompleteExpression());
    try {
      return Ok(_Parser(tokens, userFunctions, 0).parseStatement());
    } on _ParseError catch (e) {
      return Err(e.error);
    }
  }
}

/// Internal parser error (control flow, converted into a [MathError] at once).
class _ParseError implements Exception {
  _ParseError(this.error);

  /// The error.
  final MathError error;
}

class _Parser {
  _Parser(this.tokens, this.userFunctions, this.depth);

  final List<Token> tokens;
  final Set<String> userFunctions;
  int depth;
  int pos = 0;
  Token? lastConsumed;

  /// The expression of the parenthesis group parsed last.
  ///
  /// An operand that is this very object is a group as a whole: `(10%)`
  /// is the number 0.1, not the percent operand of `+`/`−`.
  Expr? _lastGroup;

  Token? get peek => pos < tokens.length ? tokens[pos] : null;

  Token? at(int offset) =>
      pos + offset < tokens.length ? tokens[pos + offset] : null;

  Token consume() {
    final t = tokens[pos++];
    lastConsumed = t;
    return t;
  }

  Never fail(MathError error) => throw _ParseError(error);

  Statement parseStatement() {
    final t0 = peek!;
    // f(x) ≔ … (Editor).
    if (t0 is UserfuncHeadTok && _isAssign(at(1))) {
      consume();
      consume();
      if (peek == null) {
        fail(IncompleteExpression(at: lastConsumed?.path));
      }
      final body = parseExpr(0);
      _expectEnd();
      return FuncDefinition(t0.name, 'x', body);
    }
    // a ≔ … (editor and linear).
    if (t0 is NameTok && t0.name.length == 1 && _isAssign(at(1))) {
      consume();
      consume();
      if (peek == null) {
        fail(IncompleteExpression(at: lastConsumed?.path));
      }
      final body = parseExpr(0);
      _expectEnd();
      return VarDefinition(t0.name, body);
    }
    // f(x) ≔ … (linear).
    if (t0 is NameTok && t0.name.length == 1 && at(1) is LParenTok) {
      final t2 = at(2);
      final t3 = at(3);
      final t4 = at(4);
      if (t2 is NameTok &&
          t3 is RParenTok &&
          t4 is OpTok &&
          t4.kind == OpKind.assign) {
        consume();
        consume();
        consume();
        consume();
        consume();
        if (t2.name != 'x') {
          fail(InvalidDefinition(reason: 'param', at: t2.path));
        }
        if (peek == null) {
          fail(IncompleteExpression(at: lastConsumed?.path));
        }
        final body = parseExpr(0);
        _expectEnd();
        return FuncDefinition(t0.name, 'x', body);
      }
    }
    // Reserved/multi-letter name before ≔.
    if (t0 is NameTok && _isAssign(at(1))) {
      fail(InvalidDefinition(reason: 'lhs', at: t0.path));
    }
    final expr = parseExpr(0);
    _expectEnd();
    return ExprStatement(expr);
  }

  bool _isAssign(Token? t) => t is OpTok && t.kind == OpKind.assign;

  void _expectEnd() {
    final t = peek;
    if (t != null) {
      fail(UnexpectedToken(at: t.path, found: _describe(t)));
    }
  }

  Expr parseExpr(int minBp) {
    if (++depth > Parser.maxDepth) fail(const RecursionTooDeep());
    try {
      var left = parsePrefix();
      while (true) {
        final t = peek;
        if (t is OpTok) {
          switch (t.kind) {
            case OpKind.plus || OpKind.minus:
              if (10 < minBp) return left;
              consume();
              if (peek == null) fail(IncompleteExpression(at: t.path));
              final right = parseExpr(11);
              if (right is Postfix &&
                  right.op == PostfixOp.percent &&
                  !identical(right, _lastGroup)) {
                left = PercentOf(
                  t.kind == OpKind.plus ? BinaryOp.add : BinaryOp.sub,
                  left,
                  right.operand,
                  source: t.path,
                );
              } else {
                left = Binary(
                  t.kind == OpKind.plus ? BinaryOp.add : BinaryOp.sub,
                  left,
                  right,
                  source: t.path,
                );
              }
              continue;
            case OpKind.times || OpKind.div:
              if (20 < minBp) return left;
              consume();
              if (peek == null) fail(IncompleteExpression(at: t.path));
              final right = parseExpr(21);
              left = Binary(
                t.kind == OpKind.times ? BinaryOp.mul : BinaryOp.div,
                left,
                right,
                source: t.path,
              );
              continue;
            case OpKind.caret:
              if (50 < minBp) return left;
              consume();
              if (peek == null) fail(IncompleteExpression(at: t.path));
              final exp = _parseTightOperand(t);
              left = Binary(BinaryOp.pow, left, exp, source: t.path);
              continue;
            case OpKind.assign:
              fail(UnexpectedToken(at: t.path, found: '≔'));
          }
        }
        if (t is PostfixTok) {
          if (50 < minBp) return left;
          consume();
          left = Postfix(_postfixOp(t.kind), left, source: t.path);
          continue;
        }
        if (t is SupTok) {
          if (50 < minBp) return left;
          consume();
          final exp = _parseSlot(t.exponent);
          left = Binary(
            BinaryOp.pow,
            left,
            exp,
            structural: true,
            source: t.path,
          );
          continue;
        }
        if (t is SciExpTok) {
          if (50 < minBp) return left;
          if (lastConsumed is! NumberTok || left is! NumberLit) {
            fail(UnexpectedToken(at: t.path, found: '×10ⁿ'));
          }
          consume();
          final exp = _parseSlot(t.exponent);
          left = _foldSciExp(left, exp, t.path);
          continue;
        }
        if (t != null && _startsImplicit(t)) {
          if (t is NumberTok && !_implicitNumberAllowed()) {
            fail(UnexpectedToken(at: t.path, found: _describe(t)));
          }
          if (40 < minBp) return left;
          final right = parseExpr(41);
          left = Binary(
            BinaryOp.mul,
            left,
            right,
            implicit: true,
            source: t.path,
          );
          continue;
        }
        return left;
      }
    } finally {
      depth--;
    }
  }

  Expr parsePrefix() {
    final t = peek;
    if (t is OpTok && (t.kind == OpKind.plus || t.kind == OpKind.minus)) {
      consume();
      if (peek == null) fail(IncompleteExpression(at: t.path));
      final operand = parseExpr(30);
      if (t.kind == OpKind.plus) return operand;
      return Unary(UnaryOp.neg, operand, source: t.path);
    }
    return parsePrimary();
  }

  /// Operand of a linear `^` or `√`: optional signs, then exactly one
  /// postfix-level operand (`^` chains stay right-associative).
  ///
  /// Implicit multiplication does not continue the operand, so
  /// `e^(-x)sin(x)` is `e^(-x)·sin(x)` and `x^2y` is `x^2·y`.
  Expr _parseTightOperand(Token opener) {
    final signs = <OpTok>[];
    while (true) {
      final t = peek;
      if (t is! OpTok || (t.kind != OpKind.plus && t.kind != OpKind.minus)) {
        break;
      }
      consume();
      signs.add(t);
    }
    if (peek == null) fail(IncompleteExpression(at: opener.path));
    var operand = parseExpr(41);
    for (final sign in signs.reversed) {
      if (sign.kind == OpKind.minus) {
        operand = Unary(UnaryOp.neg, operand, source: sign.path);
      }
    }
    return operand;
  }

  Expr parsePrimary() {
    final t = peek;
    if (t == null) fail(const IncompleteExpression());
    switch (t) {
      case NumberTok(:final value, :final sci):
        consume();
        return NumberLit(value, source: t.path, sci: sci);
      case NameTok():
        return _parseName(t);
      case AnsTok():
        consume();
        return AnsRef(source: t.path);
      case ValueChipTok(:final value):
        consume();
        return ValueLit(value, source: t.path);
      case FractionTok(:final numerator, :final denominator):
        consume();
        final num = _parseSlot(numerator);
        final den = _parseSlot(denominator);
        return Binary(BinaryOp.div, num, den, structural: true, source: t.path);
      case RootTok(:final index, :final radicand):
        consume();
        final idx = index == null ? null : _parseSlot(index);
        final rad = _parseSlot(radicand);
        return RootExpr(idx, rad, source: t.path);
      case ParenTok(:final content):
        consume();
        return _lastGroup = _parseSlot(content);
      case AbsTok(:final content):
        consume();
        return Call(const BuiltinRef('abs'), [
          _parseSlot(content),
        ], source: t.path);
      case FuncTok(:final function, :final base, :final args):
        consume();
        return _parseFuncTok(t, function, base, args);
      case SupTok():
        fail(UnexpectedToken(at: t.path, found: '^'));
      case SciExpTok():
        fail(UnexpectedToken(at: t.path, found: '×10ⁿ'));
      case SqrtTok():
        consume();
        if (peek == null) fail(IncompleteExpression(at: t.path));
        return RootExpr(null, _parseTightOperand(t), source: t.path);
      case LParenTok():
        consume();
        if (peek == null) fail(IncompleteExpression(at: t.path));
        if (peek is RParenTok) fail(IncompleteExpression(at: peek?.path));
        final inner = parseExpr(0);
        _expectRParen();
        return _lastGroup = inner;
      case RParenTok() ||
          ArgSepTok() ||
          OpTok() ||
          PostfixTok() ||
          UserfuncHeadTok():
        fail(UnexpectedToken(at: t.path, found: _describe(t)));
    }
  }

  void _expectRParen() {
    final closing = peek;
    if (closing == null) fail(const IncompleteExpression());
    if (closing is! RParenTok) {
      fail(UnexpectedToken(at: closing.path, found: _describe(closing)));
    }
    consume();
  }

  Expr _parseName(NameTok t) {
    final name = t.name;
    if (name == 'pi') {
      consume();
      return ConstRef(MathConst.pi, source: t.path);
    }
    if (name == 'e') {
      consume();
      return ConstRef(MathConst.e, source: t.path);
    }
    final builtin = Builtins.byLinearName[name];
    if (builtin != null) {
      if (builtin.kind == BuiltinKind.structural) {
        return _parseStructuralCall(t, builtin);
      }
      consume();
      if (builtin.arity == 0) {
        if (peek is LParenTok) {
          consume();
          final closing = peek;
          if (closing == null) fail(IncompleteExpression(at: t.path));
          if (closing is! RParenTok) {
            fail(
              InvalidArgument(
                at: closing.path,
                fn: builtin.id,
                reason: 'arity',
              ),
            );
          }
          consume();
        }
        return Call(builtin.ref, [], source: t.path);
      }
      if (peek is! LParenTok) {
        fail(UnexpectedToken(at: peek?.path, found: _describeOrEnd(peek)));
      }
      consume();
      return Call(builtin.ref, _parseCallArgs(builtin, t), source: t.path);
    }
    if (name.length == 1) {
      if (userFunctions.contains(name) && at(1) is LParenTok) {
        consume();
        consume();
        if (peek == null) fail(IncompleteExpression(at: t.path));
        if (peek is RParenTok) fail(IncompleteExpression(at: peek?.path));
        final arg = parseExpr(0);
        final closing = peek;
        if (closing == null) fail(IncompleteExpression(at: t.path));
        if (closing is ArgSepTok) {
          fail(InvalidArgument(at: closing.path, fn: name, reason: 'arity'));
        }
        if (closing is! RParenTok) {
          fail(UnexpectedToken(at: closing.path, found: _describe(closing)));
        }
        consume();
        return Call(UserFunctionRef(name), [arg], source: t.path);
      }
      consume();
      return VarRef(name, source: t.path);
    }
    fail(UnexpectedToken(at: t.path, found: name));
  }

  List<Expr> _parseCallArgs(BuiltinFunction builtin, NameTok head) {
    if (peek == null) fail(IncompleteExpression(at: head.path));
    if (peek is RParenTok) fail(IncompleteExpression(at: peek?.path));
    final args = <Expr>[parseExpr(0)];
    while (peek is ArgSepTok) {
      consume();
      if (peek == null) fail(IncompleteExpression(at: head.path));
      if (peek is RParenTok) fail(IncompleteExpression(at: peek?.path));
      args.add(parseExpr(0));
    }
    final closing = peek;
    if (closing == null) fail(IncompleteExpression(at: head.path));
    if (closing is! RParenTok) {
      fail(UnexpectedToken(at: closing.path, found: _describe(closing)));
    }
    consume();
    if (args.length != builtin.arity) {
      fail(InvalidArgument(at: head.path, fn: builtin.id, reason: 'arity'));
    }
    return args;
  }

  Expr _parseStructuralCall(NameTok t, BuiltinFunction builtin) {
    consume();
    if (peek is! LParenTok) {
      fail(UnexpectedToken(at: peek?.path, found: _describeOrEnd(peek)));
    }
    consume();
    if (peek == null) fail(IncompleteExpression(at: t.path));
    if (peek is RParenTok) fail(IncompleteExpression(at: peek?.path));
    final first = parseExpr(0);
    final middle = peek;
    if (builtin.id == 'sqrt') {
      if (middle == null) fail(IncompleteExpression(at: t.path));
      if (middle is ArgSepTok) {
        fail(InvalidArgument(at: middle.path, fn: 'sqrt', reason: 'arity'));
      }
      if (middle is! RParenTok) {
        fail(UnexpectedToken(at: middle.path, found: _describe(middle)));
      }
      consume();
      return RootExpr(null, first, source: t.path);
    }
    // root(n, a)
    if (middle == null) fail(IncompleteExpression(at: t.path));
    if (middle is RParenTok) {
      fail(InvalidArgument(at: middle.path, fn: 'root', reason: 'arity'));
    }
    if (middle is! ArgSepTok) {
      fail(UnexpectedToken(at: middle.path, found: _describe(middle)));
    }
    consume();
    if (peek == null) fail(IncompleteExpression(at: t.path));
    if (peek is RParenTok) fail(IncompleteExpression(at: peek?.path));
    final second = parseExpr(0);
    final closing = peek;
    if (closing == null) fail(IncompleteExpression(at: t.path));
    if (closing is ArgSepTok) {
      fail(InvalidArgument(at: closing.path, fn: 'root', reason: 'arity'));
    }
    if (closing is! RParenTok) {
      fail(UnexpectedToken(at: closing.path, found: _describe(closing)));
    }
    consume();
    return RootExpr(first, second, source: t.path);
  }

  Expr _parseFuncTok(
    FuncTok t,
    FunctionRef function,
    SlotStream? base,
    List<SlotStream> args,
  ) {
    if (function == const BuiltinRef('log_base')) {
      if (base == null || args.length != 1) {
        fail(InvalidArgument(at: t.path, fn: 'log', reason: 'arity'));
      }
      return Call(function, [
        _parseSlot(base),
        _parseSlot(args[0]),
      ], source: t.path);
    }
    if (function case UserFunctionRef(:final name)) {
      if (args.length != 1) {
        fail(InvalidArgument(at: t.path, fn: name, reason: 'arity'));
      }
      return Call(function, [_parseSlot(args[0])], source: t.path);
    }
    final builtin = Builtins.byId[function.id];
    if (builtin == null || builtin.kind != BuiltinKind.function) {
      fail(UnexpectedToken(at: t.path, found: function.id));
    }
    if (args.length != builtin.arity) {
      fail(InvalidArgument(at: t.path, fn: builtin.id, reason: 'arity'));
    }
    return Call(function, [
      for (final a in args) _parseSlot(a),
    ], source: t.path);
  }

  Expr _parseSlot(SlotStream slot) {
    if (slot.isEmpty) fail(IncompleteExpression(at: slot.path));
    // Slot nesting counts towards the depth (entry +1).
    final sub = _Parser(slot.tokens, userFunctions, depth + 1);
    final expr = sub.parseExpr(0);
    final trailing = sub.peek;
    if (trailing != null) {
      fail(UnexpectedToken(at: trailing.path, found: _describe(trailing)));
    }
    return expr;
  }

  Expr _foldSciExp(NumberLit m, Expr exp, EditorPath? path) {
    final e = _sciExpInt(exp);
    if (e != null && e.bitLength <= 20) {
      final shift = Rational.clampDecimalExponent(e, m.value.num, m.value.den);
      if (shift >= 0) {
        return NumberLit(
          RationalValue(m.value.num * Rational.pow10(shift), m.value.den),
          source: path,
        );
      }
      return NumberLit(
        RationalValue(m.value.num, m.value.den * Rational.pow10(-shift)),
        source: path,
      );
    }
    // Non-integer exponent: resolve to m·10^e.
    return Binary(
      BinaryOp.mul,
      m,
      Binary(
        BinaryOp.pow,
        NumberLit(RationalValue.fromInt(10), source: path),
        exp,
        source: path,
      ),
      source: path,
    );
  }

  /// Integer exponent for `×10ⁿ`: literal or negated literal.
  /// The parser does not evaluate; everything else is resolved.
  static BigInt? _sciExpInt(Expr exp) {
    if (exp is NumberLit && exp.value.isInteger) return exp.value.num;
    if (exp is Unary && exp.op == UnaryOp.neg) {
      final operand = exp.operand;
      if (operand is NumberLit && operand.value.isInteger) {
        return -operand.value.num;
      }
    }
    return null;
  }

  bool _startsImplicit(Token? t) =>
      t is NumberTok ||
      t is NameTok ||
      t is AnsTok ||
      t is ValueChipTok ||
      t is FractionTok ||
      t is RootTok ||
      t is ParenTok ||
      t is AbsTok ||
      t is FuncTok ||
      t is LParenTok ||
      t is SqrtTok;

  /// A number after a number is invalid; after names, parentheses,
  /// postfix and structures it is implicit multiplication.
  bool _implicitNumberAllowed() =>
      lastConsumed is NameTok ||
      lastConsumed is RParenTok ||
      lastConsumed is PostfixTok ||
      lastConsumed is FractionTok ||
      lastConsumed is SupTok ||
      lastConsumed is RootTok ||
      lastConsumed is ParenTok ||
      lastConsumed is AbsTok ||
      lastConsumed is FuncTok ||
      lastConsumed is SciExpTok ||
      lastConsumed is ValueChipTok ||
      lastConsumed is AnsTok;

  PostfixOp _postfixOp(PostfixKind kind) => switch (kind) {
    PostfixKind.factorial => PostfixOp.factorial,
    PostfixKind.percent => PostfixOp.percent,
    PostfixKind.degree => PostfixOp.degree,
  };

  String _describeOrEnd(Token? t) => t == null ? 'end' : _describe(t);

  String _describe(Token t) => switch (t) {
    NumberTok(:final value) => '$value',
    NameTok(:final name) => name,
    AnsTok() => 'ans',
    ValueChipTok() => 'value',
    OpTok(:final kind) => switch (kind) {
      OpKind.plus => '+',
      OpKind.minus => '−',
      OpKind.times => '×',
      OpKind.div => '÷',
      OpKind.caret => '^',
      OpKind.assign => '≔',
    },
    PostfixTok(:final kind) => switch (kind) {
      PostfixKind.factorial => '!',
      PostfixKind.percent => '%',
      PostfixKind.degree => '°',
    },
    LParenTok() => '(',
    RParenTok() => ')',
    ArgSepTok() => ',',
    SqrtTok() => '√',
    FractionTok() => 'fraction',
    SupTok() => 'power',
    SciExpTok() => '×10ⁿ',
    RootTok() => 'root',
    ParenTok() => 'parenthesis',
    AbsTok() => 'absolute value',
    FuncTok(:final function) => function.id,
    UserfuncHeadTok(:final name) => '$name(x)',
  };
}
