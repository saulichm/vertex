import '../foundation/chars.dart';
import '../foundation/errors.dart';
import '../foundation/function_ref.dart';
import '../foundation/path.dart';
import '../foundation/result.dart';
import '../number/value.dart';
import '../syntax/tokens.dart';
import 'base_literal.dart';
import 'nodes.dart';

/// Linearizes an editor row into the token stream of the parser
/// (concept 10.2, A.2).
///
/// Numbers come from maximal digit sequences (with at most one decimal
/// separator `.`/`,`); a second separator is [UnexpectedToken].
/// `0b`/`0o`/`0x` sequences at the start of digits become a base
/// literal (semantics as in the linear lexer). Structures become their
/// structure tokens with [SlotStream]s; the parser reports empty slots
/// as [IncompleteExpression]. the user function node `f(x)` + `≔` at
/// the start of the row becomes the definition head [UserfuncHeadTok]
/// (A.2), otherwise it stays a call.
Result<List<Token>, MathError> tokenizeRow(MathRow row) {
  try {
    return Ok(_tokenize(row, EditorPath()));
  } on _TokenizeError catch (e) {
    return Err(e.error);
  }
}

/// Internal tokenizer error (control flow, converted into a [MathError]
/// at once).
class _TokenizeError implements Exception {
  _TokenizeError(this.error);

  /// The error.
  final MathError error;
}

/// `true` if [row] starts with a definition head: a user function node
/// with exactly the argument `x`, followed by `≔` (A.2).
bool isDefinitionHead(MathRow row) =>
    row.length >= 2 && _isUserHead(row[0]) && _isAssignNode(row[1]);

/// Name of the definition head (only call with [isDefinitionHead]).
String definitionHeadName(MathRow row) =>
    ((row[0] as FuncNode).function as UserFunctionRef).name;

/// Definition head: a user function node with exactly the argument `x`.
bool _isUserHead(MathNode node) {
  if (node is! FuncNode) return false;
  if (node.function is! UserFunctionRef || node.base != null) return false;
  if (node.args.length != 1) return false;
  final arg = node.args[0];
  return arg.length == 1 &&
      arg[0] is CharNode &&
      (arg[0] as CharNode).char == 'x';
}

bool _isAssignNode(MathNode node) =>
    node is SymbolNode && node.kind == SymbolKind.assign;

List<Token> _tokenize(MathRow row, EditorPath path) {
  final out = <Token>[];
  var i = 0;
  if (isDefinitionHead(row)) {
    out.add(UserfuncHeadTok(definitionHeadName(row), path: path));
    i = 1; // The ≔ runs through the loop normally.
  }
  final digits = StringBuffer();
  var separators = 0;

  void flushNumber() {
    if (digits.isEmpty) return;
    out.add(NumberTok(_numberValue(digits.toString()), path: path));
    digits.clear();
    separators = 0;
  }

  while (i < row.length) {
    final node = row[i];
    if (node is CharNode && node.char == '0' && isBaseLiteralStart(row, i)) {
      // A base literal (`0x…`) becomes a single number token.
      switch (scanBaseLiteral(row, i)) {
        case Err(:final error):
          throw _TokenizeError(UnexpectedToken(at: path, found: error));
        case Ok(value: final literal?):
          out.add(NumberTok(literal.value, path: path));
          i = literal.end;
          continue;
        case Ok():
          break;
      }
    }
    if (node is CharNode && isDigitOrSeparatorChar(node.char)) {
      if (node.char == '.' || node.char == ',') {
        separators++;
        if (separators > 1) {
          throw _TokenizeError(UnexpectedToken(at: path, found: node.char));
        }
      }
      digits.write(node.char);
      i++;
      continue;
    }
    flushNumber();
    out.add(_mapNode(node, path, i));
    i++;
  }
  flushNumber();
  return out;
}

/// Builds the rational value of a digit sequence (at most one separator).
///
/// A lone separator without digits counts as 0 (forgiving preview while
/// typing e.g. `.5`).
RationalValue _numberValue(String text) {
  final sep = text.indexOf(RegExp('[.,]'));
  final intText = sep < 0 ? text : text.substring(0, sep);
  final fracText = sep < 0 ? '' : text.substring(sep + 1);
  final intPart = intText.isEmpty ? BigInt.zero : BigInt.parse(intText);
  if (fracText.isEmpty) return RationalValue(intPart, BigInt.one);
  final scale = BigInt.from(10).pow(fracText.length);
  return RationalValue(intPart * scale + BigInt.parse(fracText), scale);
}

Token _mapNode(MathNode node, EditorPath path, int nodeIndex) {
  SlotStream slot(MathRow content, int slotIndex) {
    final p = path.child(PathStep(nodeIndex, slotIndex));
    return SlotStream(_tokenize(content, p), path: p);
  }

  switch (node) {
    case CharNode(:final char):
      return switch (char) {
        '+' => OpTok(OpKind.plus, path: path),
        '−' => OpTok(OpKind.minus, path: path),
        '×' => OpTok(OpKind.times, path: path),
        '÷' => OpTok(OpKind.div, path: path),
        _ when isLowerChar(char) => NameTok(char, path: path),
        _ => throw _TokenizeError(UnexpectedToken(at: path, found: char)),
      };
    case SymbolNode(:final kind):
      return switch (kind) {
        SymbolKind.pi => NameTok('pi', path: path),
        SymbolKind.e => NameTok('e', path: path),
        SymbolKind.ans => AnsTok(path: path),
        SymbolKind.assign => OpTok(OpKind.assign, path: path),
        SymbolKind.degree => PostfixTok(PostfixKind.degree, path: path),
        SymbolKind.percent => PostfixTok(PostfixKind.percent, path: path),
        SymbolKind.factorial => PostfixTok(PostfixKind.factorial, path: path),
      };
    case FractionNode(:final whole, :final numerator, :final denominator):
      final shift = whole == null ? 0 : 1;
      final fraction = FractionTok(
        slot(numerator, shift),
        slot(denominator, shift + 1),
        path: path,
      );
      if (whole == null) return fraction;
      final negative = whole.nodes.firstOrNull == const CharNode('−');
      return ParenTok(
        SlotStream([
          ParenTok(slot(whole, 0), path: path),
          OpTok(negative ? OpKind.minus : OpKind.plus, path: path),
          fraction,
        ], path: path),
        path: path,
      );
    case SupNode(:final exponent):
      return SupTok(slot(exponent, 0), path: path);
    case RootNode(index: final rootIndex, :final radicand):
      final index = rootIndex == null ? null : slot(rootIndex, 0);
      return RootTok(
        index,
        slot(radicand, rootIndex == null ? 0 : 1),
        path: path,
      );
    case ParenNode(:final content):
      return ParenTok(slot(content, 0), path: path);
    case AbsNode(:final content):
      return AbsTok(slot(content, 0), path: path);
    case FuncNode(:final function, :final base, :final args):
      final baseStream = base == null ? null : slot(base, 0);
      final shift = base == null ? 0 : 1;
      return FuncTok(
        function,
        [for (var a = 0; a < args.length; a++) slot(args[a], a + shift)],
        base: baseStream,
        path: path,
      );
    case SciExpNode(:final exponent):
      return SciExpTok(slot(exponent, 0), path: path);
    case ValueChipNode(:final value):
      return ValueChipTok(value, path: path);
  }
}
