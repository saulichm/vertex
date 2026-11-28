import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/region.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../l10n/src/app_localizations.dart';
import '../../math_render/math_view.dart';
import '../../state/editor_events.dart';
import '../../state/editor_notifier.dart';
import '../../state/history.dart';
import '../../state/settings.dart';
import 'formatted_value.dart';
import 'function_card.dart';
import 'store_as.dart';

/// History stream (concept 5.1): oldest at the top and newest at the
/// bottom, next to the input below it; with [newestFirst] the other
/// way round.
///
/// Automatically scrolls to the newest entry after new entries. Empty
/// state: three example rows (a tap loads one into the input).
final class HistoryStream extends ConsumerStatefulWidget {
  const HistoryStream({
    super.key,
    this.includeCurrent = false,
    this.newestFirst = false,
    this.onLeave,
  });

  /// Newest entry at the top, older ones below it (a sheet, where no
  /// input sits below the list).
  final bool newestFirst;

  /// Also lists the calculation that is on display. Next to the display
  /// it would appear twice; in a sheet that covers the display it would
  /// be missing.
  final bool includeCurrent;

  /// Called when an entry leaves the list for the input or the graph
  /// (a sheet that hosts the list closes).
  final VoidCallback? onLeave;

  @override
  ConsumerState<HistoryStream> createState() => _HistoryStreamState();
}

final class _HistoryStreamState extends ConsumerState<HistoryStream> {
  final ScrollController _scroll = ScrollController();

  /// Whether the list has already jumped to the end once (first build).
  bool _initialScrolled = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Jumps to the newest entry: the start of the list with
  /// [HistoryStream.newestFirst], otherwise its end. The length of a
  /// lazily built list is only exact after the layout at the end, hence
  /// up to [retries] follow-up jumps.
  void _toNewest([int retries = 3]) {
    if (!mounted || !_scroll.hasClients) return;
    if (widget.newestFirst) {
      if (_scroll.offset != 0) _scroll.jumpTo(0);
      return;
    }
    final max = _scroll.position.maxScrollExtent;
    if ((_scroll.offset - max).abs() <= 1) return;
    _scroll.jumpTo(max);
    if (retries > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _toNewest(retries - 1),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(historyProvider.select((h) => h.entries));
    // The displayed current calculation sits below the history in the
    // display; it only appears in the list after AC or new input.
    final currentId = widget.includeCurrent
        ? null
        : ref.watch(currentCalcProvider.select((c) => c?.id));
    final entries = currentId == null
        ? all
        : [
            for (final e in all)
              if (e.id != currentId) e,
          ];
    ref.listen<int>(
      historyProvider.select((h) => h.entries.length),
      (_, _) =>
          WidgetsBinding.instance.addPostFrameCallback((_) => _toNewest()),
    );
    ref.listen<String?>(
      currentCalcProvider.select((c) => c?.id),
      (_, _) =>
          WidgetsBinding.instance.addPostFrameCallback((_) => _toNewest()),
    );
    // Also when the only entry is the calculation in the display: an
    // empty area looked broken.
    if (entries.isEmpty) return _Examples(onLeave: widget.onLeave);
    // Jump only on the first build and for new entries (listener
    // above): changes to older entries (a tap toggles the
    // representation) should not change the position.
    if (!_initialScrolled) {
      _initialScrolled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _toNewest());
    }
    final last = entries.length - 1;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: entries.length,
      itemBuilder: (context, index) => HistoryEntryCard(
        entry: entries[widget.newestFirst ? last - index : index],
        onLeave: widget.onLeave,
      ),
    );
  }
}

/// Confirmed calculation with the result on the line below.
///
/// As on a school calculator, expression and result stay after `=`,
/// regardless of whether the history is visible. AC or new input
/// discards the display; the history entry stays. Uses
/// [HistoryEntryCard] (a tap loads or toggles).
final class CurrentCalcDisplay extends ConsumerWidget {
  const CurrentCalcDisplay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentCalcProvider);
    final inputEmpty = ref.watch(
      calculatorEditorProvider.select((s) => s.root.nodes.isEmpty),
    );
    if (current == null || !inputEmpty) return const SizedBox.shrink();
    // Current state (e.g. toggled representation) from the history.
    final entry = ref.watch(
      historyProvider.select(
        (h) => h.entries.where((e) => e.id == current.id).firstOrNull,
      ),
    );
    return SizedBox(
      key: const ValueKey('currentCalc'),
      child: HistoryEntryCard(
        key: ValueKey(current.id),
        entry: entry ?? current,
        current: true,
      ),
    );
  }
}

/// History entry: expression on the left (17 pt, secondary), result on
/// the right.
///
/// As the current calculation ([current]), expression and result sit on
/// separate, reserved lines. Long expressions scroll horizontally; long
/// results are shrunk.
/// A tap on the expression loads it into the input (UC10), a tap on the
/// result toggles decimal/fraction. Definitions show a label, functions
/// the hint "Function of x" (actions follow in M6/M7).
final class HistoryEntryCard extends ConsumerWidget {
  const HistoryEntryCard({
    super.key,
    required this.entry,
    this.current = false,
    this.onLeave,
  });

  /// Entry.
  final HistoryEntry entry;

  /// Shown as the current calculation above the input.
  final bool current;

  /// See [HistoryStream.onLeave].
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    void load() {
      ref.read(calculatorEditorProvider.notifier).replaceInput(entry.input);
      onLeave?.call();
    }

    final expression = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: load,
      child: MathView(
        key: ValueKey('entry:${entry.id}'),
        row: entry.input,
        fontSize: current ? VxType.currentExpr.fontSize! : 17,
        textColor: colors.text2,
        secondaryColor: colors.text2,
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: current ? 0 : 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (current) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: VxTokens.displayLineMinHeight,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: expression,
                ),
              ),
            ),
            if (entry.kind == HistoryKind.function)
              FunctionCard(body: entry.input, preview: true)
            else
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: VxTokens.displayLineMinHeight,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _trailing(context, ref, load),
                  ),
                ),
              ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: expression),
                const SizedBox(width: 12),
                _trailing(context, ref, load),
              ],
            ),
          if (!current && entry.kind == HistoryKind.function)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FunctionCard(body: entry.input, onLeave: onLeave),
              ),
            ),
        ],
      ),
    );
  }

  /// Right side: result, definition label or placeholder.
  Widget _trailing(BuildContext context, WidgetRef ref, VoidCallback load) {
    final l10n = AppLocalizations.of(context);
    final result = entry.result;
    if (entry.kind == HistoryKind.calculation && result != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ref.read(historyProvider.notifier).cycleDisplay(entry.id),
        onLongPressStart: (details) =>
            storeResultAsVariable(context, ref, entry, details.globalPosition),
        child: _ResultView(
          entry: entry,
          result: result,
          fontSize: current ? VxType.currentResult.fontSize! : 24,
        ),
      );
    }
    final label = switch (entry.kind) {
      HistoryKind.variableDefinition => l10n.historyKindVariable,
      HistoryKind.functionDefinition => l10n.historyKindFunction,
      _ => null,
    };
    if (label == null) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: load,
      child: Text(label, style: _labelStyle(context)),
    );
  }

  TextStyle _labelStyle(BuildContext context) =>
      VxType.label.copyWith(color: VxColors.of(context).text2);
}

/// Result of an entry, formatted with the current number settings and
/// the representation chosen for the entry.
final class _ResultView extends ConsumerWidget {
  const _ResultView({
    required this.entry,
    required this.result,
    required this.fontSize,
  });

  final HistoryEntry entry;
  final Value result;
  final double fontSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(numberSettingsProvider);
    final locale = regionLocaleOf(context);
    return FormattedValueView(
      formatted: Formatter.format(
        result,
        displayFormat(settings, locale),
        override: entry.display,
      ),
      fontSize: fontSize,
      separator: resolveSeparator(settings, locale),
      grouping: settings.digitGrouping,
    );
  }
}

/// Example rows in the empty state (concept 5.1).
final class _Examples extends ConsumerWidget {
  const _Examples({this.onLeave});

  /// See [HistoryStream.onLeave].
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    void load(MathRow row) {
      ref.read(calculatorEditorProvider.notifier).replaceInput(row);
      onLeave?.call();
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        _example(
          0,
          colors,
          () => load(_ex1),
          MathView(
            row: _ex1,
            fontSize: 17,
            textColor: colors.text3,
            secondaryColor: colors.text3,
            tertiaryColor: colors.text3,
          ),
        ),
        _example(
          1,
          colors,
          () => load(_ex2),
          MathView(
            row: _ex2,
            fontSize: 17,
            textColor: colors.text3,
            secondaryColor: colors.text3,
            tertiaryColor: colors.text3,
          ),
        ),
        _example(
          2,
          colors,
          () => load(_ex3),
          Row(
            children: [
              MathView(
                row: _ex3,
                fontSize: 17,
                textColor: colors.text3,
                secondaryColor: colors.text3,
                tertiaryColor: colors.text3,
              ),
              const SizedBox(width: 8),
              Text(
                '→ ${l10n.tabGraph}',
                style: VxType.label.copyWith(color: colors.text3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _example(
    int index,
    VxColors colors,
    VoidCallback load,
    Widget child,
  ) => Padding(
    key: ValueKey('example:$index'),
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: load,
      child: child,
    ),
  );
}

MathRow _chars(String text) =>
    MathRow([for (final c in text.runes.map(String.fromCharCode)) CharNode(c)]);

/// `1/3 + 1/6`.
final MathRow _ex1 = MathRow([
  FractionNode(numerator: _chars('1'), denominator: _chars('3')),
  const CharNode('+'),
  FractionNode(numerator: _chars('1'), denominator: _chars('6')),
]);

/// `sin(30°)`.
final MathRow _ex2 = MathRow([
  FuncNode(
    function: const BuiltinRef('sin'),
    args: [
      MathRow([..._chars('30').nodes, const SymbolNode(SymbolKind.degree)]),
    ],
  ),
]);

/// `x² − 2`.
final MathRow _ex3 = MathRow([
  const CharNode('x'),
  SupNode(exponent: _chars('2')),
  const CharNode('−'),
  const CharNode('2'),
]);
