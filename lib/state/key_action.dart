import 'package:vertex_math/vertex_math.dart';

/// Key action: mapped to [EditorOps] (concept 11.4).
///
/// Value objects with equality (specs and tests compare actions).
sealed class KeyAction {
  const KeyAction();
}

/// Change the sign of the current operand (±).
final class ToggleSignAction extends KeyAction {
  const ToggleSignAction();

  @override
  bool operator ==(Object other) => other is ToggleSignAction;
  @override
  int get hashCode => runtimeType.hashCode;
}

/// Toggle engineering notation of the confirmed result.
final class ToggleEngineeringFormAction extends KeyAction {
  const ToggleEngineeringFormAction();

  @override
  bool operator ==(Object other) => other is ToggleEngineeringFormAction;
  @override
  int get hashCode => runtimeType.hashCode;
}

/// Insert a character (digit, separator, operator, letter).
final class InsertCharAction extends KeyAction {
  const InsertCharAction(this.char);

  final String char;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InsertCharAction && other.char == char);

  @override
  int get hashCode => Object.hash(InsertCharAction, char);
}

/// Type a letter (hardware keyboard, concept 6.7).
///
/// Like [InsertCharAction], but sequences that form a function name
/// (`sin`, `sqrt`, `ln`, `pi`, `ans`, …) are automatically converted
/// into the function template or symbol.
final class TypeLetterAction extends KeyAction {
  const TypeLetterAction(this.letter);

  final String letter;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TypeLetterAction && other.letter == letter);

  @override
  int get hashCode => Object.hash(TypeLetterAction, letter);
}

/// Insert a symbol (`π`, `e`, `ans`, `≔`, `°`, `%`, `!`).
final class InsertSymbolAction extends KeyAction {
  const InsertSymbolAction(this.kind);

  final SymbolKind kind;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InsertSymbolAction && other.kind == kind);

  @override
  int get hashCode => Object.hash(InsertSymbolAction, kind);
}

/// Fraction template (`□/□`, smart fraction).
final class FractionAction extends KeyAction {
  const FractionAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is FractionAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Mixed fraction with whole, numerator and denominator slots.
final class MixedFractionAction extends KeyAction {
  const MixedFractionAction();
  @override
  bool operator ==(Object other) => other is MixedFractionAction;
  @override
  int get hashCode => runtimeType.hashCode;
}

/// Power template (`□ⁿ`, cursor into the exponent).
final class PowerAction extends KeyAction {
  const PowerAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is PowerAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `x²` (exponent prefilled, cursor after it).
final class SquareAction extends KeyAction {
  const SquareAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SquareAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `x⁻¹` (exponent prefilled, cursor after it).
final class InverseAction extends KeyAction {
  const InverseAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is InverseAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `eˣ` (`e` + power, cursor in the exponent).
final class ExpEAction extends KeyAction {
  const ExpEAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ExpEAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `10ˣ` (`10` + power, cursor in the exponent).
final class Exp10Action extends KeyAction {
  const Exp10Action();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Exp10Action;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Root (`√□`, cursor in the radicand).
final class RootAction extends KeyAction {
  const RootAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is RootAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Root with index (`ⁿ√□`, cursor in the index).
final class NthRootAction extends KeyAction {
  const NthRootAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is NthRootAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Open a parenthesis (with a ghost closing parenthesis).
final class OpenParenAction extends KeyAction {
  const OpenParenAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is OpenParenAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Leave the innermost or all enclosing parentheses.
final class CloseParenAction extends KeyAction {
  const CloseParenAction({this.all = false});

  final bool all;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is CloseParenAction && other.all == all);

  @override
  int get hashCode => Object.hash(CloseParenAction, all);
}

/// Absolute value (`|x|`).
final class AbsAction extends KeyAction {
  const AbsAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AbsAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Insert a function (builtin or user function).
final class FuncAction extends KeyAction {
  const FuncAction(this.function);

  final FunctionRef function;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FuncAction && other.function == function);

  @override
  int get hashCode => Object.hash(FuncAction, function);
}

/// `×10ⁿ` exponent.
final class SciExpAction extends KeyAction {
  const SciExpAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SciExpAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Delete (`⌫`, rules in 7.5).
final class BackspaceAction extends KeyAction {
  const BackspaceAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is BackspaceAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Clear the input (AC, undoable).
final class ClearAction extends KeyAction {
  const ClearAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ClearAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Cursor left/right (7.4).
final class MoveLeftAction extends KeyAction {
  const MoveLeftAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is MoveLeftAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Cursor left/right (7.4).
final class MoveRightAction extends KeyAction {
  const MoveRightAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is MoveRightAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Set the cursor to the tap position (hit test).
final class SetCursorAction extends KeyAction {
  const SetCursorAction(this.cursor);

  final Cursor cursor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetCursorAction && other.cursor == cursor);

  @override
  int get hashCode => Object.hash(SetCursorAction, cursor);
}

/// Undo / redo (toolbar).
final class UndoAction extends KeyAction {
  const UndoAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is UndoAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Undo / redo (toolbar, long press).
final class RedoAction extends KeyAction {
  const RedoAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is RedoAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Commit (`=`, concept 6.5).
final class CommitAction extends KeyAction {
  const CommitAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is CommitAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `x³` (second function of `x²`, exponent prefilled, cursor after it).
final class CubeAction extends KeyAction {
  const CubeAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is CubeAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `S⇔D`: toggle the displayed result between fraction and decimal,
/// like the key of the same name on school calculators.
final class ToggleResultFormAction extends KeyAction {
  const ToggleResultFormAction();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ToggleResultFormAction;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// `f(x) ≔` (second function of the function key): redefine [name].
///
/// Puts the definition head in front of the input; if it is empty, the
/// body follows (`f(x) ≔ ▏`), otherwise the input becomes the body.
final class DefineFunctionAction extends KeyAction {
  const DefineFunctionAction(this.name);

  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DefineFunctionAction && other.name == name);

  @override
  int get hashCode => Object.hash(DefineFunctionAction, name);
}

/// Function key (`f`/`g`/`h`): call if defined, otherwise the start of
/// a definition (`f(x) ≔ `, concept 6.3).
final class FunctionKeyAction extends KeyAction {
  const FunctionKeyAction(this.name);

  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FunctionKeyAction && other.name == name);

  @override
  int get hashCode => Object.hash(FunctionKeyAction, name);
}

/// Store as (`→□`): defines [name] with the current input and commits
/// (concept 6.3).
final class StoreAsAction extends KeyAction {
  const StoreAsAction(this.name);

  final String name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is StoreAsAction && other.name == name);

  @override
  int get hashCode => Object.hash(StoreAsAction, name);
}

/// Select the display base (Sys page: 2/8/10/16).
final class DisplayBaseAction extends KeyAction {
  const DisplayBaseAction(this.radix);

  /// Base (2/8/10/16).
  final int radix;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DisplayBaseAction && other.radix == radix);

  @override
  int get hashCode => Object.hash(DisplayBaseAction, radix);
}

/// Hex digit `a`–`f` of the Sys page (concept 6.3).
///
/// Unlike [InsertCharAction] (variables `a`–`f`), always a digit in the
/// selected number system: starts a `0x` literal if needed.
final class BaseDigitAction extends KeyAction {
  const BaseDigitAction(this.digit);

  /// Digit (`a`–`f`, lower case).
  final String digit;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BaseDigitAction && other.digit == digit);

  @override
  int get hashCode => Object.hash(BaseDigitAction, digit);
}

/// Inserts [text] as characters (one undo step, e.g. the `0x` prefix).
final class InsertTextAction extends KeyAction {
  const InsertTextAction(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InsertTextAction && other.text == text);

  @override
  int get hashCode => Object.hash(InsertTextAction, text);
}

/// Inserts a value chip (constant picker).
final class InsertChipAction extends KeyAction {
  const InsertChipAction(this.value);

  final Value value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InsertChipAction && other.value == value);

  @override
  int get hashCode => Object.hash(InsertChipAction, value);
}

/// Insert a finished mathematical expression, structured, at the cursor.
final class InsertExpressionAction extends KeyAction {
  const InsertExpressionAction(this.expression);

  final MathRow expression;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InsertExpressionAction && other.expression == expression);

  @override
  int get hashCode => Object.hash(InsertExpressionAction, expression);
}
