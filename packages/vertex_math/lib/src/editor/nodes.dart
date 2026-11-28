import '../foundation/function_ref.dart';

import 'package:meta/meta.dart';

import '../number/value.dart';

/// A row: a list of nodes (concept 11.1).
///
/// Rows are immutable; [nodes] cannot be modified.
@immutable
final class MathRow {
  /// Creates a row from [nodes] (default: empty).
  const MathRow([this.nodes = const []]);

  /// The nodes of the row.
  final List<MathNode> nodes;

  /// `true` for an empty row.
  bool get isEmpty => nodes.isEmpty;

  /// Number of nodes.
  int get length => nodes.length;

  /// Node at [index].
  MathNode operator [](int index) => nodes[index];

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MathRow || other.nodes.length != nodes.length) return false;
    for (var i = 0; i < nodes.length; i++) {
      if (other.nodes[i] != nodes[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(nodes);

  @override
  String toString() => 'MathRow($nodes)';
}

/// A node in the editor tree (concept 7.2, 11.1).
sealed class MathNode {
  const MathNode();
}

/// Single character: digit, `.`/`,`, operator `+ − × ÷`, letter `a`–`z`.
@immutable
final class CharNode extends MathNode {
  /// Creates a character node ([char] must be exactly one character).
  const CharNode(this.char) : assert(char.length == 1);

  /// The character.
  final String char;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is CharNode && other.char == char);

  @override
  int get hashCode => char.hashCode;

  @override
  String toString() => "CharNode('$char')";
}

/// Symbol kinds (concept 7.2).
enum SymbolKind {
  /// The constant `π`.
  pi,

  /// Euler's number `e`.
  e,

  /// Last result `ans`.
  ans,

  /// Definition `≔`.
  assign,

  /// Degree postfix `°`.
  degree,

  /// Percent postfix `%`.
  percent,

  /// Factorial postfix `!`.
  factorial,
}

/// Symbol node: `π`, `e`, `ans`, `≔`, `°`, `%`, `!`.
@immutable
final class SymbolNode extends MathNode {
  /// Creates a symbol node.
  const SymbolNode(this.kind);

  /// The symbol kind.
  final SymbolKind kind;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is SymbolNode && other.kind == kind);

  @override
  int get hashCode => kind.hashCode;

  @override
  String toString() => 'SymbolNode($kind)';
}

/// 2D fraction with numerator and denominator.
@immutable
final class FractionNode extends MathNode {
  /// Creates a fraction (default: both slots empty).
  const FractionNode({
    this.whole,
    this.numerator = const MathRow(),
    this.denominator = const MathRow(),
  });

  /// Whole-number slot of a mixed fraction, otherwise null.
  final MathRow? whole;

  /// The numerator.
  final MathRow numerator;

  /// The denominator.
  final MathRow denominator;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FractionNode &&
          other.whole == whole &&
          other.numerator == numerator &&
          other.denominator == denominator);

  @override
  int get hashCode => Object.hash(whole, numerator, denominator);

  @override
  String toString() => 'FractionNode($whole, $numerator, $denominator)';
}

/// Superscript exponent, binds to the preceding element.
@immutable
final class SupNode extends MathNode {
  /// Creates a power (default: empty exponent).
  const SupNode({this.exponent = const MathRow()});

  /// The exponent.
  final MathRow exponent;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SupNode && other.exponent == exponent);

  @override
  int get hashCode => exponent.hashCode;

  @override
  String toString() => 'SupNode($exponent)';
}

/// Root with optional index and radicand.
@immutable
final class RootNode extends MathNode {
  /// Creates a root ([index] `null` = square root).
  const RootNode({this.index, this.radicand = const MathRow()});

  /// The root index (`null` for the square root).
  final MathRow? index;

  /// The radicand.
  final MathRow radicand;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RootNode && other.index == index && other.radicand == radicand);

  @override
  int get hashCode => Object.hash(index, radicand);

  @override
  String toString() => 'RootNode($index, $radicand)';
}

/// Parenthesis with content.
@immutable
final class ParenNode extends MathNode {
  /// Creates a parenthesis (default: empty content).
  const ParenNode({this.content = const MathRow()});

  /// The content.
  final MathRow content;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParenNode && other.content == content);

  @override
  int get hashCode => content.hashCode;

  @override
  String toString() => 'ParenNode($content)';
}

/// Absolute value with content.
@immutable
final class AbsNode extends MathNode {
  /// Creates an absolute value (default: empty content).
  const AbsNode({this.content = const MathRow()});

  /// The content.
  final MathRow content;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is AbsNode && other.content == content);

  @override
  int get hashCode => content.hashCode;

  @override
  String toString() => 'AbsNode($content)';
}

/// Function call: [function] with arguments and an optional base.
@immutable
final class FuncNode extends MathNode {
  /// Creates a function node.
  const FuncNode({required this.function, this.base, this.args = const []});

  /// The called function (builtin or user function).
  final FunctionRef function;

  /// Base row (`log_base` only).
  final MathRow? base;

  /// Argument rows (length = arity).
  final List<MathRow> args;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FuncNode ||
        other.function != function ||
        other.base != base ||
        other.args.length != args.length) {
      return false;
    }
    for (var i = 0; i < args.length; i++) {
      if (other.args[i] != args[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(function, base, Object.hashAll(args));

  @override
  String toString() => 'FuncNode($function, $base, $args)';
}

/// `×10` with a superscript exponent slot.
@immutable
final class SciExpNode extends MathNode {
  /// Creates a power-of-ten node (default: empty exponent).
  const SciExpNode({this.exponent = const MathRow()});

  /// The exponent.
  final MathRow exponent;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SciExpNode && other.exponent == exponent);

  @override
  int get hashCode => exponent.hashCode;

  @override
  String toString() => 'SciExpNode($exponent)';
}

/// Atomic value chip from history or graph (concept 7.2).
@immutable
final class ValueChipNode extends MathNode {
  /// Creates a value chip.
  const ValueChipNode({required this.value, this.sourceHistoryId});

  /// The full-precision value.
  final Value value;

  /// ID of the history entry the chip comes from (`null` = unknown).
  final String? sourceHistoryId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ValueChipNode &&
          other.value == value &&
          other.sourceHistoryId == sourceHistoryId);

  @override
  int get hashCode => Object.hash(value, sourceHistoryId);

  @override
  String toString() => 'ValueChipNode($value)';
}

/// Slots of a node in navigation order (concept 7.4, 11.1).
extension Slots on MathNode {
  /// The slot rows: fraction = numerator, denominator; root = index,
  /// radicand (without an index only the radicand); func = base,
  /// arguments; leaves = empty.
  List<MathRow> get slots => switch (this) {
    CharNode() || SymbolNode() || ValueChipNode() => const [],
    FractionNode(:final whole, :final numerator, :final denominator) => [
      ?whole,
      numerator,
      denominator,
    ],
    SupNode(:final exponent) => [exponent],
    RootNode(:final index, :final radicand) =>
      index == null ? [radicand] : [index, radicand],
    ParenNode(:final content) => [content],
    AbsNode(:final content) => [content],
    FuncNode(:final base, :final args) => base == null ? args : [base, ...args],
    SciExpNode(:final exponent) => [exponent],
  };

  /// Returns a copy with slot [index] = [row].
  ///
  /// Throws [ArgumentError] for an invalid [index] (also for leaves).
  MathNode withSlot(int index, MathRow row) {
    if (index < 0 || index >= slots.length) {
      throw ArgumentError.value(index, 'index', 'outside the slots');
    }
    final node = this;
    return switch (node) {
      CharNode() || SymbolNode() || ValueChipNode() =>
        throw ArgumentError.value(index, 'index', 'a leaf has no slots'),
      FractionNode(:final whole, :final numerator, :final denominator) =>
        FractionNode(
          whole: whole == null
              ? null
              : index == 0
              ? row
              : whole,
          numerator: index == (whole == null ? 0 : 1) ? row : numerator,
          denominator: index == (whole == null ? 1 : 2) ? row : denominator,
        ),
      SupNode() => SupNode(exponent: row),
      RootNode() =>
        node.index == null
            ? RootNode(radicand: row)
            : index == 0
            ? RootNode(index: row, radicand: node.radicand)
            : RootNode(index: node.index, radicand: row),
      ParenNode() => ParenNode(content: row),
      AbsNode() => AbsNode(content: row),
      FuncNode(:final function, :final base, :final args) =>
        base == null
            ? FuncNode(
                function: function,
                args: [
                  for (var i = 0; i < args.length; i++)
                    if (i == index) row else args[i],
                ],
              )
            : index == 0
            ? FuncNode(function: function, base: row, args: args)
            : FuncNode(
                function: function,
                base: base,
                args: [
                  for (var i = 0; i < args.length; i++)
                    if (i == index - 1) row else args[i],
                ],
              ),
      SciExpNode() => SciExpNode(exponent: row),
    };
  }
}
