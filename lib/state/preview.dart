import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import 'editor_events.dart';
import 'editor_notifier.dart';
import 'history.dart';
import 'settings.dart';
import 'workspace.dart';

/// Live preview state (concept 5.1).
sealed class PreviewState {
  const PreviewState();
}

/// Show nothing (empty, incomplete, error or a single value).
final class PreviewHidden extends PreviewState {
  const PreviewHidden();
}

/// Calculation result (the widget formats it with the locale).
final class PreviewResult extends PreviewState {
  const PreviewResult(this.value);

  final Value value;
}

/// Definition ("Defines `a`").
final class PreviewDefines extends PreviewState {
  const PreviewDefines({required this.name, required this.isFunction});

  final String name;
  final bool isFunction;
}

/// Expression with a free `x` (function card).
final class PreviewFunction extends PreviewState {
  const PreviewFunction(this.input);

  /// Input row (mini graph, actions).
  final MathRow input;
}

/// Evaluation of the current input (shared by the preview and the
/// number system conversion, so the input is evaluated once).
final _liveEvalProvider = Provider((ref) {
  final input = ref.watch(calculatorEditorProvider.select((s) => s.root));
  final env = ref.watch(environmentProvider);
  final ans = ref.watch(historyProvider.select((h) => h.ans));
  final angleMode = ref.watch(settingsProvider.select((s) => s.angleMode));
  return evaluateEditorInput(
    row: input,
    env: env,
    ans: ans,
    angleMode: angleMode,
  );
});

/// Value of the input while typing (`null` if empty, incomplete, an
/// error, a definition or an expression with a free `x`). Unlike the
/// preview this includes a single number: `255` converts to `FF`.
final liveValueProvider = Provider<Value?>((ref) {
  final eval = ref.watch(_liveEvalProvider);
  if (eval.empty || eval.error != null) return null;
  if (eval.statement is! ExprStatement) return null;
  if (eval.resolved?.isFunctionOfX ?? false) return null;
  return eval.value;
});

/// Live preview: parse + evaluate the input, synchronously (concept 16.4/6).
///
/// Errors of any kind hide the preview; the commit shows them.
final livePreviewProvider = Provider<PreviewState>((ref) {
  final input = ref.watch(calculatorEditorProvider.select((s) => s.root));
  final eval = ref.watch(_liveEvalProvider);
  if (eval.empty || eval.singleValue || eval.error != null) {
    return const PreviewHidden();
  }
  switch (eval.statement) {
    case ExprStatement():
      if (eval.resolved?.isFunctionOfX ?? false) {
        return PreviewFunction(input);
      }
      final value = eval.value;
      if (value == null) return const PreviewHidden();
      return PreviewResult(value);
    case VarDefinition(:final name):
      return PreviewDefines(name: name, isFunction: false);
    case FuncDefinition(:final name):
      return PreviewDefines(name: name, isFunction: true);
    case null:
      return const PreviewHidden();
  }
});

/// Value for the number system conversion: the value of the input
/// while typing, otherwise the result confirmed with `=`. Without a
/// value the rows stay empty; the space stays reserved.
final baseConversionValueProvider = Provider<Value?>((ref) {
  final empty = ref.watch(
    calculatorEditorProvider.select((s) => s.root.isEmpty),
  );
  if (!empty) return ref.watch(liveValueProvider);
  final current = ref.watch(currentCalcProvider);
  return current?.kind == HistoryKind.calculation ? current?.result : null;
});
