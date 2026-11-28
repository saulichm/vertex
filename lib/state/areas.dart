import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Primary area (concept 4.1).
enum AppArea {
  /// Calculator.
  calculator,

  /// Graph.
  graph,
}

/// Active primary area (point card and function card switch
/// programmatically; the segmented control also writes here).
final class ActiveAreaNotifier extends Notifier<AppArea> {
  @override
  AppArea build() => AppArea.calculator;

  /// Shows [area].
  void show(AppArea area) {
    if (state != area) state = area;
  }

  /// Shows the calculator.
  void showCalculator() => show(AppArea.calculator);

  /// Shows the graph.
  void showGraph() => show(AppArea.graph);
}

/// Active primary area (see [ActiveAreaNotifier]).
final activeAreaProvider = NotifierProvider<ActiveAreaNotifier, AppArea>(
  ActiveAreaNotifier.new,
);
