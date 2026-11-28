import 'package:vertex_math/vertex_math.dart';

import '../l10n/src/app_localizations.dart';
import '../state/key_action.dart';
import 'layout_spec.dart';

/// Spoken label of a key (concept 10.13).
///
/// Function names come from the registry ([BuiltinFunction.speech]),
/// structure words ("fraction", "square", "square root", "equals") from
/// l10n. Digits, operators, letters and variable names stay raw text
/// (screen readers read them correctly).
String keySpeechLabel(AppLocalizations l10n, KeySpec spec) {
  final action = spec.action;
  // `✓` (commit in the function/definition editors, confirm in the
  // numeric variant) is "done", not "equals".
  final label = spec.label;
  if (spec.id == 'equals' && label is TextLabel && label.text == '✓') {
    return l10n.speechDone;
  }
  if (action != null) {
    final byAction = _byAction(l10n, action);
    if (byAction != null) return byAction;
  }
  final byId = _byId(l10n, spec.id);
  if (byId != null) return byId;
  return switch (spec.label) {
    TextLabel(:final text) => text,
    MathLabel() => spec.id,
  };
}

String? _byAction(AppLocalizations l10n, KeyAction action) {
  switch (action) {
    case ToggleSignAction():
      return l10n.speechToggleSign;
    case ToggleEngineeringFormAction():
      return l10n.speechEngineering;
    case FuncAction(:final function):
      return switch (function) {
        UserFunctionRef(:final name) => name,
        BuiltinRef(:final id) => Builtins.byId[id]?.speech,
      };
    case InsertSymbolAction(:final kind):
      return switch (kind) {
        SymbolKind.assign => l10n.speechAssign,
        SymbolKind.degree => l10n.speechDegree,
        SymbolKind.percent => l10n.speechPercent,
        SymbolKind.factorial => l10n.speechFactorial,
        SymbolKind.ans => l10n.speechAns,
        SymbolKind.pi || SymbolKind.e => null,
      };
    case MixedFractionAction():
      return l10n.speechMixedFraction;
    case FractionAction():
      return l10n.speechFraction;
    case PowerAction():
      return l10n.speechPower;
    case SquareAction():
      return l10n.speechSquare;
    case CubeAction():
      return l10n.speechCube;
    case ToggleResultFormAction():
      return l10n.speechToggleForm;
    case DefineFunctionAction(:final name):
      return l10n.speechDefineFunc(name);
    case InverseAction():
      return l10n.speechInverse;
    case ExpEAction():
      return l10n.speechExpE;
    case Exp10Action():
      return l10n.speechExp10;
    case RootAction():
      return l10n.speechRoot;
    case NthRootAction():
      return l10n.speechNthRoot;
    case OpenParenAction():
      return l10n.speechLParen;
    case CloseParenAction(:final all):
      return all ? l10n.speechCloseAllParens : l10n.speechRParen;
    case AbsAction():
      return l10n.speechAbs;
    case SciExpAction():
      return l10n.speechSciExp;
    case BackspaceAction():
      return l10n.speechBackspace;
    case ClearAction():
      return l10n.speechClear;
    case MoveLeftAction():
      return l10n.speechLeft;
    case MoveRightAction():
      return l10n.speechRight;
    case CommitAction():
      return l10n.speechEquals;
    case UndoAction():
      return l10n.speechUndo;
    case FunctionKeyAction(:final name):
      return name;
    case StoreAsAction():
      return l10n.speechStore;
    case DisplayBaseAction(:final radix):
      return switch (radix) {
        2 => l10n.speechBase2,
        8 => l10n.speechBase8,
        16 => l10n.speechBase16,
        _ => l10n.speechBase10,
      };
    case InsertCharAction():
    case TypeLetterAction():
    case SetCursorAction():
    case RedoAction():
    case InsertTextAction():
    case InsertChipAction():
    case InsertExpressionAction():
    case BaseDigitAction():
      return null;
  }
}

/// Actions without a [KeyAction] (pickers, tabs, confirm).
String? _byId(AppLocalizations l10n, String id) => switch (id) {
  'sto' => l10n.speechStore,
  'rcl' => l10n.speechRecall,
  'shift' => l10n.speechShift,
  'const' => l10n.constTitle,
  'mathconst' => l10n.mathConstTitle,
  'tab:std' => l10n.speechTabStd,
  'tab:sys' => l10n.speechTabSys,
  'tab:more' => l10n.speechTabMore,
  'letter:close' => l10n.speechClose,
  _ => null,
};
