import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/region.dart';
import '../model/viewport.dart';
import 'failure_log.dart';
import 'history.dart';
import 'persistence.dart';
import 'preview.dart';
import 'settings.dart';
import 'workspace.dart';

/// Compiled graph functions: [compiled] contains a [CompiledFn] for
/// each visible, error-free function; [errors] the error for each
/// visible function with an error (for the row icon, concept 8.7);
/// [empty] the names without sample points in the current viewport
/// ("Not defined in the visible range").
///
/// Bodies are re-parsed and compiled on every workspace change (late
/// binding: variable and function changes take effect live).
@immutable
final class GraphFunctions {
  const GraphFunctions({
    this.compiled = const {},
    this.errors = const {},
    this.empty = const {},
  });

  final Map<String, CompiledFn> compiled;
  final Map<String, MathError> errors;
  final Set<String> empty;
}

/// Compiled visible functions (see [GraphFunctions]).
///
/// Compiling does not depend on the viewport and therefore lives in
/// [_graphCompiledProvider]: pan/zoom only re-samples `empty` and
/// leaves the closures (and with them the curve cache) unchanged.
final graphFunctionsProvider = Provider<GraphFunctions>((ref) {
  final compiled = ref.watch(_graphCompiledProvider);
  return GraphFunctions(
    compiled: compiled.compiled,
    errors: compiled.errors,
    empty: _emptyInViewport(ref, compiled.compiled),
  );
});

final _graphCompiledProvider = Provider<GraphFunctions>((ref) {
  final workspace = ref.watch(workspaceProvider);
  final env = ref.watch(environmentProvider);
  final angleMode = ref.watch(settingsProvider.select((s) => s.angleMode));
  // `ans` changes with every calculation. Only watch it if a function
  // uses it: otherwise each result would recompile and re-sample all
  // curves, also while the graph is off stage.
  final ans = ref.watch(graphUsesAnsProvider)
      ? ref.watch(historyProvider.select((h) => h.ans))
      : ref.read(historyProvider).ans;
  final userFunctions = env.functions.keys.toSet();
  final compiled = <String, CompiledFn>{};
  final errors = <String, MathError>{};
  for (final fn in workspace.functions.values) {
    if (!fn.visible) continue;
    final error = _compileInto(
      fn.name,
      fn.body,
      compiled,
      env: env,
      userFunctions: userFunctions,
      angleMode: angleMode,
      ans: ans,
    );
    if (error != null) errors[fn.name] = error;
  }
  return GraphFunctions(compiled: compiled, errors: errors);
});

/// Decimal separator for [context], watching only the separator
/// preference. The settings as a whole change with every committed pan
/// (stored viewport); watching them would rebuild every function row
/// and the canvas each time.
String watchDecimalSeparator(WidgetRef ref, BuildContext context) =>
    resolveSeparator(
      Settings(
        separator: ref.watch(settingsProvider.select((s) => s.separator)),
      ),
      regionLocaleOf(context),
    );

/// `true` if a function body refers to `ans` (directly; called
/// functions are bodies as well, so all of them are checked).
final graphUsesAnsProvider = Provider<bool>((ref) {
  final functions = ref.watch(workspaceProvider.select((w) => w.functions));
  return functions.values.any((def) => bodyUsesAns(def.body));
});

/// `true` if [body] contains the `ans` symbol at any depth.
bool bodyUsesAns(MathRow body) {
  bool visit(Object? json) {
    if (json is Map) return json.values.any(visit);
    if (json is List) return json.any(visit);
    return json == SymbolKind.ans.name;
  }

  return visit(EditorJson.rowToJson(body));
}

/// Names of compiled functions without sample points in the current
/// viewport.
///
/// Only runs on commits (provider viewport, not the live viewport).
Set<String> _emptyInViewport(Ref ref, Map<String, CompiledFn> compiled) {
  if (compiled.isEmpty) return const {};
  final size = ref.watch(graphCanvasSizeProvider);
  if (size.isEmpty) return const {};
  final stored = ref.watch(graphViewportProvider);
  final vp = PlotViewport.fromGraph(
    stored ?? ref.watch(graphStandardViewportProvider),
    size,
  );
  final empty = <String>{};
  for (final entry in compiled.entries) {
    final polys = sampleFunction(
      entry.value,
      xMin: vp.xMin,
      xMax: vp.xMax,
      unitsPerPxX: vp.unitsPerPxX,
      yToPx: vp.yToPx,
      viewHeightPx: vp.sizePx.height,
      // Only "is there anything": coarse is enough.
      baseStepPx: 4,
      maxDepth: 3,
      evaluationsPerStep: 4,
    );
    if (polys.isEmpty) empty.add(entry.key);
  }
  return empty;
}

/// Compiles the body [body] of [name] into [compiled].
/// Returns the error, or `null` on success.
MathError? _compileInto(
  String name,
  MathRow body,
  Map<String, CompiledFn> compiled, {
  required Environment env,
  required Set<String> userFunctions,
  required AngleMode angleMode,
  required Value ans,
}) {
  final result = _compile(
    body,
    env: env,
    userFunctions: userFunctions,
    angleMode: angleMode,
    ans: ans,
  );
  final fn = result.fn;
  if (fn != null) compiled[name] = fn;
  return result.error;
}

/// Compiles [body] as a function of `x` (late binding).
///
/// For ad hoc expressions (table from the calculator, mini graph).
/// `null` on any error.
CompiledFn? compileExpression({
  required MathRow body,
  required Environment env,
  required AngleMode angleMode,
  required Value ans,
}) => _compile(
  body,
  env: env,
  userFunctions: env.functions.keys.toSet(),
  angleMode: angleMode,
  ans: ans,
).fn;

/// Compiles [body] as a function of `x`: the function, or the error.
///
/// The engine reports every failure it expects (syntax, unknown name,
/// a definition instead of an expression) as an [Err] value and has no
/// exception type of its own. Whatever is thrown here is therefore a
/// defect, in the engine or in this pipeline. It is logged
/// ([logFailure]) and reported as an invalid body: a function that
/// trips a defect shows its error mark instead of taking the graph,
/// which is rebuilt from the stored functions on every launch, down
/// with it.
({CompiledFn? fn, MathError? error}) _compile(
  MathRow body, {
  required Environment env,
  required Set<String> userFunctions,
  required AngleMode angleMode,
  required Value ans,
}) {
  try {
    final tokens = tokenizeRow(body);
    if (tokens is Err<List<Token>, MathError>) {
      return (fn: null, error: tokens.error);
    }
    final parsed = Parser.parse(
      (tokens as Ok<List<Token>, MathError>).value,
      userFunctions: userFunctions,
    );
    if (parsed is Err<Statement, MathError>) {
      return (fn: null, error: parsed.error);
    }
    final statement = (parsed as Ok<Statement, MathError>).value;
    if (statement is! ExprStatement) {
      return (fn: null, error: const InvalidDefinition(reason: 'body'));
    }
    final resolved = Resolver.resolve(statement, env);
    if (resolved is Err<ResolvedStatement, MathError>) {
      return (fn: null, error: resolved.error);
    }
    return (
      fn: Compiler.compile(statement.expr, env, angleMode, ans: ans),
      error: null,
    );
  } on Object catch (error, stack) {
    logFailure('Compiling a graph function', error, stack);
    return (fn: null, error: const InvalidDefinition(reason: 'body'));
  }
}

/// Compiled preview curve: function and body hash (cache key).
typedef GraphPreview = ({CompiledFn fn, int bodyHash});

/// Preview curve (expanded, concept 5.7): the calculator input with a
/// free `x`, compiled, or `null` (no function, error).
///
/// The canvas shows it dashed (concept 9.7); only "Graph ▸" makes it
/// permanent.
final graphPreviewProvider = Provider<GraphPreview?>((ref) {
  final preview = ref.watch(livePreviewProvider);
  if (preview is! PreviewFunction) return null;
  final fn = compileExpression(
    body: preview.input,
    env: ref.watch(environmentProvider),
    angleMode: ref.watch(settingsProvider.select((s) => s.angleMode)),
    ans: ref.watch(historyProvider.select((h) => h.ans)),
  );
  if (fn == null) return null;
  return (fn: fn, bodyHash: preview.input.hashCode);
});

/// Editing state of the function list (concept 5.2/8.7).
@immutable
final class GraphEditState {
  const GraphEditState({this.name, this.isNew = false, this.valid = true});

  /// Name of the function being edited (`null` = not editing).
  final String? name;

  /// `true` when created via "＋" (not defined yet).
  final bool isNew;

  /// `false` when the draft is invalid (the last valid curve stays
  /// at 40 % opacity).
  final bool valid;

  GraphEditState copyWith({String? name, bool? isNew, bool? valid}) =>
      GraphEditState(
        name: name ?? this.name,
        isNew: isNew ?? this.isNew,
        valid: valid ?? this.valid,
      );

  @override
  bool operator ==(Object other) =>
      other is GraphEditState &&
      other.name == name &&
      other.isNew == isNew &&
      other.valid == valid;

  @override
  int get hashCode => Object.hash(name, isNew, valid);
}

/// Manages the editing state (see [GraphEditState]).
final class GraphEditNotifier extends Notifier<GraphEditState> {
  @override
  GraphEditState build() => const GraphEditState();

  /// Starts editing [name] ([isNew] when newly created).
  void startEdit(String name, {bool isNew = false}) {
    state = GraphEditState(name: name, isNew: isNew);
  }

  /// Remembers whether the current draft is valid.
  void setValid(bool valid) {
    if (state.valid != valid) state = state.copyWith(valid: valid);
  }

  /// Ends editing.
  void stop() => state = const GraphEditState();
}

/// Editing state of the function list.
final graphEditProvider = NotifierProvider<GraphEditNotifier, GraphEditState>(
  GraphEditNotifier.new,
);

/// Current graph viewport (`null` = standard, concept 8.2).
///
/// Gestures write to a local `ValueNotifier` while they run and only
/// commit here at the end of the gesture (persistence via settings).
final class GraphViewportNotifier extends Notifier<GraphViewport?> {
  @override
  GraphViewport? build() =>
      ref.watch(initialSettingsProvider).graph.lastViewport;

  /// Applies [viewport] (clamped) and persists it.
  void setViewport(GraphViewport viewport) {
    final clamped = viewport.clamped();
    if (state == clamped) return;
    state = clamped;
    ref.read(settingsProvider.notifier).setLastViewport(clamped);
  }

  /// Resets to the standard viewport (concept 8.2, "⌂").
  void reset() {
    if (state == null) return;
    state = null;
    ref.read(settingsProvider.notifier).setLastViewport(null);
  }
}

/// Current graph viewport (see [GraphViewportNotifier]).
final graphViewportProvider =
    NotifierProvider<GraphViewportNotifier, GraphViewport?>(
      GraphViewportNotifier.new,
    );

/// Selection state in the graph (concept 8.2/8.3): selected function,
/// trace x and, if any, the snapped or tapped POI.
///
/// Consumers check validity themselves ([name] visible and defined);
/// outdated selections count as no selection.
@immutable
final class GraphSelection {
  const GraphSelection({this.name, this.traceX, this.poi, this.traceDigits});

  /// No selection.
  static const GraphSelection none = GraphSelection();

  /// Name of the selected function (`null` = none).
  final String? name;

  /// Trace position in world x (`null` = no trace).
  final double? traceX;

  /// Snapped or tapped POI (`null` = free trace).
  final Poi? poi;

  /// Significant digits of [traceX] to show when the position was
  /// entered (`null` = traced by hand, shown rounded to its pixel). An
  /// entered position is exact: it is neither rounded nor snapped.
  final int? traceDigits;

  @override
  bool operator ==(Object other) =>
      other is GraphSelection &&
      other.name == name &&
      other.traceX == traceX &&
      other.poi == poi &&
      other.traceDigits == traceDigits;

  @override
  int get hashCode => Object.hash(name, traceX, poi, traceDigits);
}

/// Manages the selection state (see [GraphSelection]).
final class GraphSelectionNotifier extends Notifier<GraphSelection> {
  @override
  GraphSelection build() => GraphSelection.none;

  /// Selects [name] with the trace at [x] (snapped [poi], if any).
  void select(String name, double x, {Poi? poi}) {
    state = GraphSelection(name: name, traceX: x, poi: poi);
  }

  /// Moves the trace to [x] (snapped [poi], if any).
  ///
  /// No effect without a selection; [clearPoi] releases a POI again.
  void setTrace(double x, {Poi? poi, bool clearPoi = false}) {
    final name = state.name;
    if (name == null) return;
    state = GraphSelection(
      name: name,
      traceX: x,
      poi: clearPoi ? null : (poi ?? state.poi),
    );
  }

  /// Puts the trace at the entered position [x], shown with [digits]
  /// significant digits (see [GraphSelection.traceDigits]).
  ///
  /// No effect without a selection.
  void enterTrace(double x, {required int digits}) {
    final name = state.name;
    if (name == null) return;
    state = GraphSelection(name: name, traceX: x, traceDigits: digits);
  }

  /// Clears the selection.
  void clear() {
    if (state != GraphSelection.none) state = GraphSelection.none;
  }
}

/// Selection state in the graph (see [GraphSelectionNotifier]).
final graphSelectionProvider =
    NotifierProvider<GraphSelectionNotifier, GraphSelection>(
      GraphSelectionNotifier.new,
    );

/// Canvas size (the canvas writes it on layout; "custom range"
/// computes limits from it).
final graphCanvasSizeProvider = NotifierProvider<GraphCanvasSizeNotifier, Size>(
  GraphCanvasSizeNotifier.new,
);

/// Canvas size.
final class GraphCanvasSizeNotifier extends Notifier<Size> {
  @override
  Size build() => Size.zero;

  /// Applies [size] (only on change).
  void set(Size size) {
    if (state != size) state = size;
  }
}

/// Height of the canvas obscured at the bottom, in px (resting height
/// of the function list sheet in portrait, otherwise 0). The canvas
/// writes it together with its size.
final graphObscuredBottomProvider =
    NotifierProvider<GraphObscuredBottomNotifier, double>(
      GraphObscuredBottomNotifier.new,
    );

/// Height obscured at the bottom (see [graphObscuredBottomProvider]).
final class GraphObscuredBottomNotifier extends Notifier<double> {
  @override
  double build() => 0;

  /// Applies [height] (only on change).
  void set(double height) {
    if (state != height) state = height;
  }
}

/// Half x span of the standard viewport (concept 8.2): in DEG mode with
/// at least one visible function that uses sin/cos/tan (also through
/// called functions), [autoFitDegreeSpan] (±360°), otherwise
/// [autoFitDefaultSpan] (±10).
final graphStandardSpanProvider = Provider<double>((ref) {
  final angleMode = ref.watch(settingsProvider.select((s) => s.angleMode));
  if (angleMode != AngleMode.deg) return autoFitDefaultSpan;
  final functions = ref.watch(workspaceProvider.select((w) => w.functions));
  final bodies = {
    for (final entry in functions.entries) entry.key: entry.value.body,
  };
  final usesAngles = functions.values.any(
    (def) => def.visible && usesAngleFunctions(def.body, functions: bodies),
  );
  return defaultSpanFor(angleMode: angleMode, usesAngles: usesAngles);
});

/// Standard viewport of the current canvas (concept 8.2): origin
/// centered in the visible range above the sheet, x span from
/// [graphStandardSpanProvider]. Applies as long as
/// [graphViewportProvider] is `null` (launch, ⌂, reset).
final graphStandardViewportProvider = Provider<GraphViewport>((ref) {
  final size = ref.watch(graphCanvasSizeProvider);
  return GraphViewport.standard(
    size.width,
    obscuredBottomPx: ref.watch(graphObscuredBottomProvider),
    xHalfSpan: ref.watch(graphStandardSpanProvider),
  );
});
