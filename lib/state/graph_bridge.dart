import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../model/viewport.dart';
import 'analysis.dart';
import 'areas.dart';
import 'definitions.dart';
import 'graph.dart';
import 'history.dart';
import 'settings.dart';
import 'workspace.dart';

/// "Graph ▸" flow as a callable value (concept 4.4, UC5).
///
/// The card only has a [WidgetRef] (no [Ref]); so the flow runs through
/// this provider instead of a direct call.
final graphBridgeProvider = Provider<Future<String?> Function(MathRow)>(
  (ref) =>
      (body) => defineAndShowFunction(ref, body),
);

/// "Graph ▸" flow without the flight (concept 4.4, UC5).
///
/// Defines [body] under the next free name ([funcProposalOrder]); a
/// match with the same body is reused. Makes the function visible,
/// switches the area, fits (auto-fit) and selects (trace in the middle
/// of the range, without fit at x = 0). Returns the assigned name.
///
/// Without a match and without a free name nothing happens and the
/// result is `null`: no existing definition is replaced or shown in
/// place of [body].
///
/// The morph flight (320 ms) belongs to the card ([FunctionCard]) and
/// runs in parallel: it only needs rectangles, no isolate result.
Future<String?> defineAndShowFunction(Ref ref, MathRow body) async {
  final workspace = ref.read(workspaceProvider);
  String? match;
  for (final entry in workspace.functions.entries) {
    if (entry.value.body == body) {
      match = entry.key;
      break;
    }
  }
  final workspaceNotifier = ref.read(workspaceProvider.notifier);
  final String name;
  if (match != null) {
    name = match;
  } else {
    final result = workspaceNotifier.define(NewFunction(body: body));
    if (result is! Defined) return null;
    name = result.name;
  }
  if (ref.read(workspaceProvider).functions[name]?.visible != true) {
    workspaceNotifier.toggleVisible(name);
  }
  ref.read(activeAreaProvider.notifier).showGraph();
  final size = ref.read(graphCanvasSizeProvider);
  final variables = {
    for (final entry in ref.read(workspaceProvider).variables.entries)
      entry.key: entry.value.value,
  };
  final viewport = await autoFitViewport(
    bodies: {
      for (final entry in ref.read(workspaceProvider).functions.entries)
        entry.key: entry.value.body,
      name: body,
    },
    variables: variables,
    angleMode: ref.read(settingsProvider).angleMode,
    ans: ref.read(historyProvider).ans,
    size: size,
    names: {name},
    obscuredBottom: () => ref.read(graphObscuredBottomProvider),
    run: ref.read(analysisRunnerProvider),
  );
  // The function may be gone or changed by the time the isolate
  // answers: then the fit belongs to something else.
  final current = ref.read(workspaceProvider).functions[name];
  if (current == null || current.body != body) return name;
  if (viewport != null && !size.isEmpty) {
    ref.read(graphViewportProvider.notifier).setViewport(viewport);
    final view = PlotViewport.fromGraph(viewport, size);
    ref
        .read(graphSelectionProvider.notifier)
        .select(name, (view.xMin + view.xMax) / 2);
  } else {
    ref.read(graphSelectionProvider.notifier).select(name, 0);
  }
  return name;
}
