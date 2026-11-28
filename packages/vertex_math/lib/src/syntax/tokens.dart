import '../foundation/function_ref.dart';

import 'package:meta/meta.dart';

import '../foundation/path.dart';
import '../number/value.dart';
import 'ast.dart';

/// Token in the flat stream the parser sees (concept 10.2).
///
/// Structure tokens carry their slot contents as separate
/// [SlotStream]s. Every token knows its editor path for error positions
/// (`null` for linear text).
sealed class Token {
  const Token({this.path});

  /// Editor position of the token, if known.
  final EditorPath? path;
}

/// Token stream of a slot with the path of the slot row.
@immutable
final class SlotStream {
  /// Creates a slot stream.
  SlotStream(List<Token> tokens, {this.path})
    : tokens = List.unmodifiable(tokens);

  /// The tokens of the slot.
  final List<Token> tokens;

  /// Path of the slot row (`null` for linear text).
  final EditorPath? path;

  /// `true` for an empty slot.
  bool get isEmpty => tokens.isEmpty;
}

/// Number token (exactly rational, incl. E notation from linear text).
@immutable
final class NumberTok extends Token {
  /// Creates a number token.
  const NumberTok(this.value, {super.path, this.sci});

  /// The exact value.
  final RationalValue value;

  /// Mantissa and power of ten as written, for E notation in linear
  /// text (`6.022e23`); `null` otherwise. [value] is already the
  /// product, this only keeps the notation for [NumberLit.sci].
  final ({RationalValue mantissa, int exponent})? sci;

  @override
  String toString() => 'NumberTok($value)';
}

/// Name token: a single letter or a known function/constant name.
@immutable
final class NameTok extends Token {
  /// Creates a name token.
  const NameTok(this.name, {super.path});

  /// The name.
  final String name;

  @override
  String toString() => 'NameTok($name)';
}

/// `ans` token.
@immutable
final class AnsTok extends Token {
  /// Creates an `ans` token.
  const AnsTok({super.path});

  @override
  String toString() => 'AnsTok()';
}

/// Value chip token (full-precision value from history/graph).
@immutable
final class ValueChipTok extends Token {
  /// Creates a value chip token.
  const ValueChipTok(this.value, {super.path});

  /// The value.
  final Value value;

  @override
  String toString() => 'ValueChipTok($value)';
}

/// Binary operators and assignment in the token stream.
enum OpKind {
  /// `+`.
  plus,

  /// `−`.
  minus,

  /// `×` (explicit).
  times,

  /// `÷` or `/` (explicit).
  div,

  /// `^` or `**` (linear only).
  caret,

  /// `≔` or `:=` (top level only).
  assign,
}

/// Operator token.
@immutable
final class OpTok extends Token {
  /// Creates an operator token.
  const OpTok(this.kind, {super.path});

  /// The operator kind.
  final OpKind kind;

  @override
  String toString() => 'OpTok($kind)';
}

/// Postfix kinds.
enum PostfixKind {
  /// `!`.
  factorial,

  /// `%`.
  percent,

  /// `°`.
  degree,
}

/// Postfix token.
@immutable
final class PostfixTok extends Token {
  /// Creates a postfix token.
  const PostfixTok(this.kind, {super.path});

  /// The postfix kind.
  final PostfixKind kind;

  @override
  String toString() => 'PostfixTok($kind)';
}

/// Opening parenthesis (linear only).
@immutable
final class LParenTok extends Token {
  /// Creates the token.
  const LParenTok({super.path});

  @override
  String toString() => 'LParenTok()';
}

/// Closing parenthesis (linear only).
@immutable
final class RParenTok extends Token {
  /// Creates the token.
  const RParenTok({super.path});

  @override
  String toString() => 'RParenTok()';
}

/// Argument separator `,`/`;` (linear only, in function groups).
@immutable
final class ArgSepTok extends Token {
  /// Creates the token.
  const ArgSepTok({super.path});

  @override
  String toString() => 'ArgSepTok()';
}

/// Root sign `√` (linear only, prefix).
@immutable
final class SqrtTok extends Token {
  /// Creates the token.
  const SqrtTok({super.path});

  @override
  String toString() => 'SqrtTok()';
}

/// Fraction token with numerator and denominator streams.
@immutable
final class FractionTok extends Token {
  /// Creates a fraction token.
  const FractionTok(this.numerator, this.denominator, {super.path});

  /// Numerator stream.
  final SlotStream numerator;

  /// Denominator stream.
  final SlotStream denominator;

  @override
  String toString() => 'FractionTok($numerator, $denominator)';
}

/// Power token with an exponent stream (binds to the preceding element).
@immutable
final class SupTok extends Token {
  /// Creates a power token.
  const SupTok(this.exponent, {super.path});

  /// Exponent stream.
  final SlotStream exponent;

  @override
  String toString() => 'SupTok($exponent)';
}

/// `×10ⁿ` token with an exponent stream (binds to a number).
@immutable
final class SciExpTok extends Token {
  /// Creates a `×10ⁿ` token.
  const SciExpTok(this.exponent, {super.path});

  /// Exponent stream.
  final SlotStream exponent;

  @override
  String toString() => 'SciExpTok($exponent)';
}

/// Root token with an optional index stream and a radicand stream.
@immutable
final class RootTok extends Token {
  /// Creates a root token.
  const RootTok(this.index, this.radicand, {super.path});

  /// Index stream (`null` = square root).
  final SlotStream? index;

  /// Radicand stream.
  final SlotStream radicand;

  @override
  String toString() => 'RootTok($index, $radicand)';
}

/// Structure parenthesis token with a content stream.
@immutable
final class ParenTok extends Token {
  /// Creates a parenthesis token.
  const ParenTok(this.content, {super.path});

  /// Content stream.
  final SlotStream content;

  @override
  String toString() => 'ParenTok($content)';
}

/// Absolute value token with a content stream.
@immutable
final class AbsTok extends Token {
  /// Creates an absolute value token.
  const AbsTok(this.content, {super.path});

  /// Content stream.
  final SlotStream content;

  @override
  String toString() => 'AbsTok($content)';
}

/// Function token: [function] with an optional base and argument streams.
@immutable
final class FuncTok extends Token {
  /// Creates a function token.
  FuncTok(this.function, List<SlotStream> args, {this.base, super.path})
    : args = List.unmodifiable(args);

  /// The called function.
  final FunctionRef function;

  /// Base stream (`log_base` only).
  final SlotStream? base;

  /// Argument streams (length = arity).
  final List<SlotStream> args;

  @override
  String toString() => 'FuncTok($function, $args)';
}

/// Definition head `f(x)` on the left side of `≔` (editor only).
@immutable
final class UserfuncHeadTok extends Token {
  /// Creates a definition head.
  const UserfuncHeadTok(this.name, {super.path});

  /// The function name.
  final String name;

  @override
  String toString() => 'UserfuncHeadTok($name)';
}
