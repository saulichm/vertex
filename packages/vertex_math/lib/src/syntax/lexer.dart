import '../foundation/chars.dart';
import '../foundation/errors.dart';
import '../foundation/result.dart';
import '../number/rational.dart';
import '../number/value.dart';
import 'builtins.dart';
import 'parser.dart';
import 'tokens.dart';

/// Lexer for linear text (paste, tests, hardware keyboard).
///
/// Produces the same token stream as the linearizer (M2); paths are
/// `null` because linear text has no editor positions.
abstract final class LinearLexer {
  /// Maximum length of linear text in characters.
  ///
  /// Linear text is untrusted (clipboard). The limit lies far above any
  /// expression that is entered or copied and bounds the work per token:
  /// a number literal of this length converts in about ten milliseconds,
  /// and the conversion time grows with the square of the digit count.
  static const int maxLength = 20000;

  /// Tokenizes [input].
  ///
  /// Text longer than [maxLength] is rejected as [InputTooLong]
  /// before any of it is read.
  static Result<List<Token>, MathError> tokenize(String input) {
    if (input.length > maxLength) return const Err(InputTooLong());
    try {
      return Ok(_Lexer(input).tokenizeTop());
    } on _LexError catch (e) {
      if (e.incomplete) {
        return const Err(IncompleteExpression());
      }
      if (e.tooDeep) return const Err(RecursionTooDeep());
      return Err(UnexpectedToken(found: e.found));
    }
  }
}

/// Internal lexer error (control flow, converted into a [MathError] at once).
class _LexError implements Exception {
  _LexError(this.found, {this.incomplete = false, this.tooDeep = false});

  /// Problematic character/text.
  final String found;

  /// `true` for incomplete input (open parenthesis).
  final bool incomplete;

  /// `true` for parentheses nested beyond [Parser.maxDepth].
  final bool tooDeep;
}

class _Lexer {
  _Lexer(this.input);

  final String input;
  int pos = 0;

  /// Comma mode per open parenthesis group: `true` = the comma separates arguments.
  final List<bool> _sepStack = [];

  List<Token> tokenizeTop() {
    _checkDepth();
    return _tokenizeUntil(-1);
  }

  /// Rejects parentheses nested beyond [Parser.maxDepth] up front.
  ///
  /// The parser would reject them anyway; stopping here bounds the
  /// recursion of [_tokenizeUntil] and the rescans of
  /// [_findMatchingParen] (one per level), so hostile text costs one
  /// linear pass instead of quadratic time and a stack overflow.
  void _checkDepth() {
    var depth = 0;
    for (var i = 0; i < input.length; i++) {
      final c = input.codeUnitAt(i);
      if (c == 0x28) {
        if (++depth > Parser.maxDepth) throw _LexError('(', tooDeep: true);
      } else if (c == 0x29 && depth > 0) {
        depth--;
      }
    }
  }

  /// Tokenizes up to the end of the group [endPos] (`-1` = top level).
  List<Token> _tokenizeUntil(int endPos) {
    final tokens = <Token>[];
    while (true) {
      _skipWs();
      if (pos >= input.length || pos == endPos) return tokens;
      final c = input[pos];
      if (c == ')') {
        if (endPos >= 0) return tokens;
        throw _LexError(')');
      }
      if (c == '|') {
        tokens.add(_absGroup());
        continue;
      }
      if (c == '(') {
        final prev = tokens.isEmpty ? null : tokens.last;
        final isFunc2 = prev is NameTok && Builtins.isTwoArg(prev.name);
        tokens.add(const LParenTok());
        pos++;
        final close = _findMatchingParen(pos);
        _sepStack.add(isFunc2 ? _decideSepMode(pos, close) : false);
        tokens.addAll(_tokenizeUntil(close));
        pos++; // consume ')'
        tokens.add(const RParenTok());
        _sepStack.removeLast();
        continue;
      }
      tokens.add(_token());
    }
  }

  /// Reads a `|…|` group as an absolute value token (sequential pairing:
  /// the next `|` at parenthesis depth 0 closes it).
  ///
  /// The content is tokenized in decimal mode; nested function groups
  /// get their own mode there.
  Token _absGroup() {
    final open = pos;
    var depth = 0;
    for (var i = open + 1; i < input.length; i++) {
      final c = input[i];
      if (c == '(') {
        depth++;
      } else if (c == ')') {
        if (depth == 0) break;
        depth--;
      } else if (c == '|' && depth == 0) {
        pos = open + 1;
        _sepStack.add(false);
        final inner = _tokenizeUntil(i);
        _sepStack.removeLast();
        pos = i + 1;
        return AbsTok(SlotStream(inner));
      }
    }
    throw _LexError('|', incomplete: true);
  }

  /// Finds the closing parenthesis for the one opened at [from]-1.
  int _findMatchingParen(int from) {
    var depth = 1;
    var inAbs = false;
    for (var i = from; i < input.length; i++) {
      final c = input[i];
      if (c == '|') {
        inAbs = !inAbs;
      } else if (!inAbs && c == '(') {
        depth++;
      } else if (!inAbs && c == ')') {
        depth--;
        if (depth == 0) return i;
      }
    }
    throw _LexError('(', incomplete: true);
  }

  /// Comma mode of a 2-argument function group (concept A.3): if it
  /// contains `;` at the top level, `;` separates and `,` is the decimal
  /// separator; with exactly one `,` at the top level, that one
  /// separates; otherwise decimal.
  bool _decideSepMode(int from, int to) {
    var depth = 0;
    var inAbs = false;
    var commas = 0;
    for (var i = from; i < to; i++) {
      final c = input[i];
      if (c == '|') {
        inAbs = !inAbs;
      } else if (inAbs) {
        continue;
      } else if (c == '(') {
        depth++;
      } else if (c == ')') {
        depth--;
      } else if (depth == 0 && c == ';') {
        return false;
      } else if (depth == 0 && c == ',') {
        commas++;
      }
    }
    return commas == 1;
  }

  Token _token() {
    final c = input[pos];
    if (isDigitChar(c)) return _number();
    if ((c == '.' || c == ',') && _isDigitAhead(1)) {
      if (c == ',' && _commaSeparates) {
        pos++;
        return const ArgSepTok();
      }
      return _number();
    }
    if (_isLetter(c) || c == '_') return _name();
    switch (c) {
      case '+':
        pos++;
        return const OpTok(OpKind.plus);
      case '-' || '−':
        pos++;
        return const OpTok(OpKind.minus);
      case '*':
        if (_charAt(1) == '*') {
          pos += 2;
          return const OpTok(OpKind.caret);
        }
        pos++;
        return const OpTok(OpKind.times);
      case '×' || '·':
        pos++;
        return const OpTok(OpKind.times);
      case '/':
        pos++;
        return const OpTok(OpKind.div);
      case '÷':
        pos++;
        return const OpTok(OpKind.div);
      case ':':
        if (_charAt(1) == '=') {
          pos += 2;
          return const OpTok(OpKind.assign);
        }
        pos++;
        return const OpTok(OpKind.div);
      case '^':
        pos++;
        return const OpTok(OpKind.caret);
      case '!':
        pos++;
        return const PostfixTok(PostfixKind.factorial);
      case '%':
        pos++;
        return const PostfixTok(PostfixKind.percent);
      case '°':
        pos++;
        return const PostfixTok(PostfixKind.degree);
      case ';':
        pos++;
        return const ArgSepTok();
      case ',':
        pos++;
        return _commaSeparates ? const ArgSepTok() : throw _LexError(',');
      case '√':
        pos++;
        return const SqrtTok();
      case 'π':
        pos++;
        return const NameTok('pi');
      case '≔':
        pos++;
        return const OpTok(OpKind.assign);
      // '(' and ')' are handled by _tokenizeUntil; unreachable here.
      default:
        throw _LexError(c);
    }
  }

  bool get _commaSeparates => _sepStack.isNotEmpty && _sepStack.last;

  Token _name() {
    final known = Builtins.matchLinearName(input, pos);
    if (known != null) {
      pos += known.length;
      if (known == 'ans') return const AnsTok();
      return NameTok(known);
    }
    // 'pi'/'ans' are not builtins, they are recognized here.
    if (_matchesAt('pi')) {
      pos += 2;
      return const NameTok('pi');
    }
    if (_matchesAt('ans')) {
      pos += 3;
      return const AnsTok();
    }
    final c = input[pos];
    if (isLowerChar(c)) {
      pos++;
      return NameTok(c);
    }
    throw _LexError(c);
  }

  bool _matchesAt(String word) {
    if (pos + word.length > input.length) return false;
    for (var i = 0; i < word.length; i++) {
      if (input[pos + i] != word[i]) return false;
    }
    return true;
  }

  Token _number() {
    final start = pos;
    final based = _basePrefix();
    if (based != null) {
      final lit = _baseLiteral(based, start);
      // `null`: only a prefix without a valid digit → continue in
      // decimal (e.g. `0x+1` stays `0·x+1`; pos was reset).
      if (lit != null) return NumberTok(lit);
    }
    while (pos < input.length && isDigitChar(input[pos])) {
      pos++;
    }
    final allowComma = !_commaSeparates;
    if (pos < input.length &&
        (input[pos] == '.' || (input[pos] == ',' && allowComma))) {
      pos++;
      while (pos < input.length && isDigitChar(input[pos])) {
        pos++;
      }
    }
    if (pos < input.length && (input[pos] == 'e' || input[pos] == 'E')) {
      var p = pos + 1;
      if (p < input.length && (input[p] == '+' || input[p] == '-')) p++;
      if (p < input.length && isDigitChar(input[p])) {
        pos = p;
        while (pos < input.length && isDigitChar(input[pos])) {
          pos++;
        }
      }
      // Otherwise the 'e' belongs to the following text (e.g. `2e` = 2·e).
    }
    return _literalToken(input.substring(start, pos));
  }

  /// Base after a `0` prefix (`null` = not a literal).
  ///
  /// `0b`/`0o`/`0x` (also upper case) only start a literal if at least
  /// one hex character follows; otherwise it stays the previous implicit
  /// multiplication (`0x` = `0·x`).
  int? _basePrefix() {
    if (input[pos] != '0') return null;
    final prefix = _charAt(1);
    final radix = prefix == null ? null : radixOfBasePrefix(prefix);
    if (radix == null) return null;
    final third = _charAt(2);
    if (third == null || !isHexChar(third)) return null;
    return radix;
  }

  /// Reads the base literal from [start] (`null` = no valid digit; pos
  /// is then back at [start]). Digits as in [scanBaseDigits].
  RationalValue? _baseLiteral(int radix, int start) {
    final digits = start + 2; // `0` + prefix.
    final scan = scanBaseDigits(
      digits,
      radix,
      (i) => i < input.length ? input[i] : null,
    );
    final invalid = scan.invalid;
    if (invalid != null) throw _LexError(invalid);
    if (scan.end == digits) {
      pos = start;
      return null;
    }
    pos = scan.end;
    return RationalValue(
      BigInt.parse(input.substring(digits, scan.end), radix: radix),
      BigInt.one,
    );
  }

  NumberTok _literalToken(String text) {
    // Clamp exponents (protection against 10^(10^19) explosions); the
    // honest result (overflow or underflow to 0) is preserved.
    final eIndex = text.indexOf(RegExp('[eE]'));
    if (eIndex < 0) return NumberTok(RationalValue.parse(text));
    final mantissa = text.substring(0, eIndex);
    final expStr = text.substring(eIndex + 1);
    final negativeExp = expStr.startsWith('-');
    final digits = negativeExp || expStr.startsWith('+')
        ? expStr.substring(1)
        : expStr;
    final m = RationalValue.parse(mantissa);
    final e = digits.length > 9
        ? BigInt.from(1000000000)
        : BigInt.parse(digits);
    final shift = Rational.clampDecimalExponent(
      negativeExp ? -e : e,
      m.num,
      m.den,
    );
    return NumberTok(
      RationalValue.parse('${mantissa}e$shift'),
      sci: (mantissa: m, exponent: shift),
    );
  }

  void _skipWs() {
    while (pos < input.length) {
      final c = input[pos];
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
        pos++;
      } else {
        return;
      }
    }
  }

  bool _isDigitAhead(int offset) =>
      pos + offset < input.length && isDigitChar(input[pos + offset]);

  String? _charAt(int offset) =>
      pos + offset < input.length ? input[pos + offset] : null;

  static bool _isLetter(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 97 && code <= 122) || (code >= 65 && code <= 90);
  }
}
