import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/region.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_sheet.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../graph_render/grid.dart';
import '../../keypad/vertex_keypad.dart';
import '../../l10n/src/app_localizations.dart';
import '../../model/viewport.dart';
import '../../state/active_editors.dart';
import '../../state/graph.dart';
import '../../state/history.dart';
import '../../state/numeric_fields.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';
import '../shared/number_text.dart';

/// Origin of the table (concept 5.4: behavior of a row tap).
enum TableSource {
  /// From the graph: a row tap jumps there with the trace.
  graph,

  /// From the calculator: a row tap copies the value.
  calculator,
}

/// Table column: defined function ([name]) or ad hoc expression.
@immutable
final class TableColumn {
  const TableColumn({this.name, this.colorIndex, required this.body});

  /// Function name (`null` = expression without a name: the header
  /// reads `y`).
  final String? name;

  /// Palette index (`null` = no dot).
  final int? colorIndex;

  /// Body (calculator: compiled; graph: decoration only, compiled live).
  final MathRow body;
}

/// Opens the table of values (concept 5.4).
///
/// [columns] is limited (graph: 3 + x; calculator: 1 + x); the caller
/// puts the function the table was asked for first. Start and
/// step come from the viewport (graph: left edge nicely rounded, step =
/// grid spacing) or are 0/1 (calculator).
Future<void> showTableSheet(
  BuildContext context,
  WidgetRef ref, {
  required TableSource source,
  required List<TableColumn> columns,
}) {
  final fields = ref.read(tableFieldsProvider.notifier);
  var start = 0.0;
  var step = 1.0;
  if (source == TableSource.graph) {
    final size = ref.read(graphCanvasSizeProvider);
    final stored = ref.read(graphViewportProvider);
    if (!size.isEmpty) {
      final view = PlotViewport.fromGraph(
        stored ?? ref.read(graphStandardViewportProvider),
        size,
      );
      // The grid spacing as drawn: degree steps for DEG with a
      // trigonometric function (concept 8.5).
      final degrees = ref.read(graphStandardSpanProvider) == autoFitDegreeSpan;
      step = degrees
          ? GridMath.majorStepDegrees(view.unitsPerPxX)
          : GridMath.majorStep(view.unitsPerPxX);
      start = (view.xMin / step).floor() * step;
      // Clean up floating point dust (canonical round trip).
      start = double.tryParse(formatRangeBound(start, step)) ?? 0;
    }
  }
  // Canonical strings as in the range sheet (digits relative to the
  // step, `×10ⁿ` on display).
  fields.reset([formatRangeBound(start, step), formatRangeBound(step, step)]);
  return VxSheet.show(
    context: context,
    builder: (_) => _TableSheet(
      source: source,
      columns: source == TableSource.graph
          ? columns.take(3).toList()
          : columns.take(1).toList(),
    ),
    detent: 0.9,
  );
}

class _TableSheet extends ConsumerStatefulWidget {
  const _TableSheet({required this.source, required this.columns});

  final TableSource source;
  final List<TableColumn> columns;

  @override
  ConsumerState<_TableSheet> createState() => _TableSheetState();
}

class _TableSheetState extends ConsumerState<_TableSheet> {
  bool _keypadOpen = false;

  /// x of table row [row] (0-based): `start + row·step`, rounded to the
  /// decimals of the two fields. Plain multiplication gives
  /// 0.30000000000000004 for 3·0.1, which lands on the wrong side of a
  /// gap or jump at 0.3.
  double _rowX(TableFieldsState fields, double start, double step, int row) {
    final x = start + row * step;
    int? decimals(String canonical) {
      if (canonical.contains('e')) return null;
      final dot = canonical.indexOf('.');
      return dot < 0 ? 0 : canonical.length - dot - 1;
    }

    final a = decimals(fields.fields[0]);
    final b = decimals(fields.fields[1]);
    if (a == null || b == null || !x.isFinite) return x;
    final digits = a > b ? a : b;
    if (digits > 15) return x;
    final cleaned = double.parse(x.toStringAsFixed(digits));
    return cleaned == 0 ? 0.0 : cleaned;
  }

  /// Moves the committed viewport so that the trace point ([x], [y]) is
  /// visible above the function list (scale unchanged). Nothing happens
  /// if it already is.
  void _bringIntoView(double x, double y) {
    final size = ref.read(graphCanvasSizeProvider);
    if (size.isEmpty) return;
    final GraphViewport current =
        ref.read(graphViewportProvider) ??
        ref.read(graphStandardViewportProvider);
    final obscured = ref.read(graphObscuredBottomProvider);
    final range = visibleRange(current, size, obscuredBottom: obscured);
    final marginX = 24 * current.unitsPerPxX;
    final marginY = 24 * current.unitsPerPxY;
    var centerX = current.centerX;
    var centerY = current.centerY;
    if (x < range.xMin + marginX || x > range.xMax - marginX) centerX = x;
    if (y.isFinite && (y < range.yMin + marginY || y > range.yMax - marginY)) {
      // y in the middle of the visible part.
      centerY = y - (range.yMax + range.yMin) / 2 + current.centerY;
    }
    if (centerX == current.centerX && centerY == current.centerY) return;
    ref
        .read(graphViewportProvider.notifier)
        .setViewport(current.copyWith(centerX: centerX, centerY: centerY));
  }

  double _num(String canonical) {
    final v = double.tryParse(canonical);
    return v != null && v.isFinite ? v : 0;
  }

  /// 8 significant digits with [separator] (concept 5.4).
  String _cell(double v, String separator) =>
      Formatter.formatDoubleSig(v, 8).replaceAll('.', separator);

  /// Compiled column functions (`null` = the column shows `—`).
  List<CompiledFn?> _compile() {
    final compiled = ref.watch(graphFunctionsProvider).compiled;
    final env = ref.watch(environmentProvider);
    final angleMode = ref.watch(settingsProvider.select((s) => s.angleMode));
    final ans = ref.watch(historyProvider.select((h) => h.ans));
    return [
      for (final column in widget.columns)
        // Calculator: suggestion or match, always compile the body
        // (the suggestion is still undefined).
        widget.source == TableSource.calculator || column.name == null
            ? compileExpression(
                body: column.body,
                env: env,
                angleMode: angleMode,
                ans: ans,
              )
            : compiled[column.name] ??
                  // Hidden functions are not in the graph's set.
                  compileExpression(
                    body: column.body,
                    env: env,
                    angleMode: angleMode,
                    ans: ans,
                  ),
    ];
  }

  void _onRowTap(double x, List<CompiledFn?> fns) {
    if (widget.source == TableSource.graph) {
      // The trace jumps to x (keep the current selection, else the first).
      final selection = ref.read(graphSelectionProvider);
      final names = [
        for (final c in widget.columns)
          if (c.name != null) c.name!,
      ];
      if (names.isEmpty) return;
      // The function the table was opened for (first column), unless a
      // shown function is already selected.
      final target = names.contains(selection.name)
          ? selection.name!
          : names.first;
      Navigator.of(context).pop();
      VxHaptics.play(VxHaptic.light);
      final notifier = ref.read(graphSelectionProvider.notifier);
      if (selection.name == target) {
        notifier.setTrace(x, clearPoi: true);
      } else {
        notifier.select(target, x);
      }
      final index = names.indexOf(target);
      final fn = index < fns.length ? fns[index] : null;
      _bringIntoView(x, fn == null ? double.nan : fn(x));
    } else {
      // Calculator: copy the value (toast), ignore undefined.
      if (fns.isEmpty || fns.first == null) return;
      final y = fns.first!(x);
      if (!y.isFinite) return;
      VxHaptics.play(VxHaptic.light);
      final separator = resolveSeparator(
        ref.read(settingsProvider),
        regionLocaleOf(context),
      );
      Clipboard.setData(
        ClipboardData(text: fullDouble(y, separator).replaceAll('-', '−')),
      );
      if (mounted) {
        VxSnackbar.show(
          context,
          text: AppLocalizations.of(context).copiedToast,
        );
      }
    }
  }

  void _earlier(double start, double step) {
    VxHaptics.play(VxHaptic.light);
    final fields = ref.read(tableFieldsProvider).fields;
    ref.read(tableFieldsProvider.notifier).reset([
      formatRangeBound(start - 20 * step, step.abs()),
      fields[1],
    ]);
  }

  void _confirm() {
    final active = ref.read(tableFieldsProvider).active;
    if (active == 0) {
      ref.read(tableFieldsProvider.notifier).setActive(1);
    } else {
      setState(() => _keypadOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = VxColors.of(context);
    final fields = ref.watch(tableFieldsProvider);
    final separator = resolveSeparator(
      ref.watch(settingsProvider),
      regionLocaleOf(context),
    );
    final start = _num(fields.fields[0]);
    final step = _num(fields.fields[1]);
    final fns = _compile();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.tableTitle, style: VxType.title)),
              Semantics(
                button: true,
                label: l10n.libraryClose,
                child: GestureDetector(
                  key: const ValueKey('tableSheet:close'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: VxIcon(
                        VxIconKind.x,
                        size: 20,
                        color: colors.text2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: VxTokens.space8),
          Row(
            children: [
              Expanded(
                child: _TableField(
                  fieldKey: 'tableField:start',
                  label: l10n.tableStart,
                  value: displayRangeBound(fields.fields[0], separator),
                  active: fields.active == 0,
                  onTap: () {
                    ref.read(tableFieldsProvider.notifier).setActive(0);
                    setState(() => _keypadOpen = true);
                  },
                ),
              ),
              const SizedBox(width: VxTokens.space8),
              Expanded(
                child: _TableField(
                  fieldKey: 'tableField:step',
                  label: l10n.tableStep,
                  value: displayRangeBound(fields.fields[1], separator),
                  active: fields.active == 1,
                  onTap: () {
                    ref.read(tableFieldsProvider.notifier).setActive(1);
                    setState(() => _keypadOpen = true);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: VxTokens.space8),
          _HeaderRow(columns: widget.columns, colors: colors),
          Container(height: 1, color: colors.hairline),
          if (step == 0)
            // Step 0 would repeat one row forever: say what is missing.
            Expanded(
              child: Padding(
                key: const ValueKey('tableSheet:stepHint'),
                padding: const EdgeInsets.symmetric(vertical: VxTokens.space16),
                child: Text(
                  l10n.tableStepZero,
                  style: VxType.body.copyWith(color: colors.error),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return GestureDetector(
                      key: const ValueKey('tableSheet:earlier'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _earlier(start, step),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: VxTokens.space12,
                        ),
                        child: Text(
                          l10n.tableEarlier,
                          style: VxType.body.copyWith(color: colors.text2),
                        ),
                      ),
                    );
                  }
                  final x = _rowX(fields, start, step, index - 1);
                  return GestureDetector(
                    key: ValueKey('tableRow:$index'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _onRowTap(x, fns),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: VxTokens.space8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _Cell(
                              text: _cell(x, separator),
                              colors: colors,
                            ),
                          ),
                          for (final fn in fns)
                            Expanded(
                              child: fn == null || !fn(x).isFinite
                                  ? _Cell(text: '—', colors: colors, dim: true)
                                  : _Cell(
                                      text: _cell(fn(x), separator),
                                      colors: colors,
                                    ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_keypadOpen)
            Expanded(
              child: VertexKeypad.numeric(
                target: EditorTarget.table,
                onConfirm: _confirm,
              ),
            ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.columns, required this.colors});

  final List<TableColumn> columns;
  final VxColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VxTokens.space8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'x',
              textAlign: TextAlign.right,
              style: VxType.body.copyWith(color: colors.text2),
            ),
          ),
          for (final column in columns)
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (column.colorIndex != null) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.functionColor(column.colorIndex!),
                      ),
                    ),
                    const SizedBox(width: VxTokens.space4),
                  ],
                  Text(
                    column.name == null ? 'y' : '${column.name}(x)',
                    textAlign: TextAlign.right,
                    style: VxType.body.copyWith(color: colors.text2),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.text, required this.colors, this.dim = false});

  final String text;
  final VxColors colors;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    // One line, shrunk if necessary: with several columns, 8-digit
    // values otherwise wrapped in the middle of the number
    // (`−0.642787` / `61`).
    return Padding(
      padding: const EdgeInsets.only(left: VxTokens.space8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.right,
          style: VxType.body.copyWith(
            color: dim ? colors.text3 : colors.text1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _TableField extends StatelessWidget {
  const _TableField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final String fieldKey;
  final String label;
  final String value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return GestureDetector(
      key: ValueKey(fieldKey),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: VxTokens.space12),
        decoration: BoxDecoration(
          color: colors.surface1,
          borderRadius: BorderRadius.circular(VxTokens.radiusChip),
          border: Border.all(
            color: active ? colors.signal : colors.hairline,
            width: active ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Text(label, style: VxType.body.copyWith(color: colors.text3)),
            const SizedBox(width: VxTokens.space8),
            Expanded(
              child: Text(
                value.isEmpty ? ' ' : value,
                style: VxType.keyDigit.copyWith(color: colors.text1),
                textAlign: TextAlign.right,
              ),
            ),
            if (active) ...[
              const SizedBox(width: 2),
              Container(width: 2, height: 20, color: colors.signal),
            ],
          ],
        ),
      ),
    );
  }
}
