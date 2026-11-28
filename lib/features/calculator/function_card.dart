import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../graph_render/mini_graph.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/definitions.dart';
import '../../state/graph_bridge.dart';
import '../../state/workspace.dart';
import '../shared/graph_canvas_key.dart';
import '../table/table_sheet.dart';

/// Function card: "Function of x", mini graph, actions (concept 5.1).
///
/// Appears in the history and in the live preview. If the expression is
/// already defined as a function (body comparison), a color dot is
/// shown in front. "Graph ▸" defines it (next free name), makes it
/// visible, switches the area, fits (auto-fit) and morphs the mini
/// graph into the canvas (320 ms, concept 4.4/9.9).
class FunctionCard extends ConsumerStatefulWidget {
  const FunctionCard({
    super.key,
    required this.body,
    this.preview = false,
    this.onLeave,
  });

  /// Expression with a free `x`.
  final MathRow body;

  /// Full-width preview directly below the current calculation.
  final bool preview;

  /// Called when "Graph ▸" leaves for the graph (a sheet that hosts the
  /// card closes).
  final VoidCallback? onLeave;

  @override
  ConsumerState<FunctionCard> createState() => _FunctionCardState();
}

class _FunctionCardState extends ConsumerState<FunctionCard> {
  final GlobalKey _miniKey = GlobalKey(debugLabel: 'funcCardMini');
  bool _busy = false;

  /// Defined function with the same body (`null` = undefined).
  FunctionDef? _match(Workspace workspace) {
    for (final def in workspace.functions.values) {
      if (def.body == widget.body) return def;
    }
    return null;
  }

  /// "Graph ▸" (concept 4.4, UC5): start the flight, delegate the flow.
  ///
  /// A new function needs a name: if all are in use, a message says so
  /// and nothing else happens.
  Future<void> _onGraph() async {
    if (_busy) return;
    final workspace = ref.read(workspaceProvider);
    if (_match(workspace) == null &&
        firstFreeName(workspace, funcProposalOrder) == null) {
      VxHaptics.play(VxHaptic.warning);
      VxSnackbar.show(
        context,
        text: AppLocalizations.of(context).libraryNoFreeName,
      );
      return;
    }
    _busy = true;
    try {
      VxHaptics.play(VxHaptic.light);
      _startFlight();
      final bridge = ref.read(graphBridgeProvider);
      final body = widget.body;
      final onLeave = widget.onLeave;
      if (onLeave != null) {
        // The area switches in the next frame: a sheet that closes and a
        // page switch in the same frame confuse the semantics geometry
        // (Flutter assertion).
        onLeave();
        await WidgetsBinding.instance.endOfFrame;
      }
      await bridge(body);
    } finally {
      if (mounted) _busy = false;
    }
  }

  /// "Table" (concept 5.4, UC9).
  void _onTable() {
    VxHaptics.play(VxHaptic.light);
    final workspace = ref.read(workspaceProvider);
    final match = _match(workspace);
    showTableSheet(
      context,
      ref,
      source: TableSource.calculator,
      columns: [
        TableColumn(
          // Header: match or suggestion (dot only for a match); without
          // a free name the column stays unnamed.
          name: match?.name ?? firstFreeName(workspace, funcProposalOrder),
          colorIndex: match?.colorIndex,
          body: widget.body,
        ),
      ],
    );
  }

  /// Morphs the mini graph into the canvas (320 ms, concept 9.9).
  ///
  /// Skipped with reduced motion or when rectangles are missing.
  void _startFlight() {
    if (VxMotion.reducedMotion(context)) return;
    final miniBox = _miniKey.currentContext?.findRenderObject() as RenderBox?;
    final canvasBox =
        graphCanvasKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (miniBox == null ||
        !miniBox.attached ||
        !miniBox.hasSize ||
        canvasBox == null ||
        !canvasBox.attached ||
        !canvasBox.hasSize ||
        overlayBox == null ||
        !overlayBox.hasSize) {
      return;
    }
    // The display can be scaled on small devices. Both rectangles must
    // be in overlay space including that scaling.
    final from = MatrixUtils.transformRect(
      miniBox.getTransformTo(overlayBox),
      Offset.zero & miniBox.size,
    );
    final to = MatrixUtils.transformRect(
      canvasBox.getTransformTo(overlayBox),
      Offset.zero & canvasBox.size,
    );
    final color = _miniColor(ref.read(workspaceProvider));
    final body = widget.body;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _MorphFlight(
        from: from,
        to: to,
        body: body,
        color: color,
        onDone: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }

  Color _miniColor(Workspace workspace) {
    final match = _match(workspace);
    final colors = VxColors.of(context);
    return match == null
        ? (widget.preview ? colors.signal : colors.text2)
        : colors.functionColor(match.colorIndex);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = VxColors.of(context);
    final workspace = ref.watch(workspaceProvider);
    final match = _match(workspace);
    final miniColor = _miniColor(workspace);
    if (widget.preview) {
      return SizedBox(
        key: const ValueKey('functionPreview'),
        height: VxTokens.functionPreviewHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface1,
            borderRadius: BorderRadius.circular(VxTokens.radiusKey),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final graphWidth = constraints.maxWidth < 280 ? 72.0 : 104.0;
                return Row(
                  children: [
                    MiniGraph(
                      key: _miniKey,
                      body: widget.body,
                      color: miniColor,
                      size: Size(graphWidth, 56),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            l10n.functionOfX,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: VxType.label.copyWith(color: colors.text2),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: _CardAction(
                                  actionKey: 'funcCard:graph',
                                  label: l10n.cardGraph,
                                  onTap: _onGraph,
                                  prominent: true,
                                ),
                              ),
                              Expanded(
                                child: _CardAction(
                                  actionKey: 'funcCard:table',
                                  label: l10n.cardTable,
                                  onTap: _onTable,
                                  prominent: true,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (match != null) ...[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.functionColor(match.colorIndex),
            ),
          ),
          const SizedBox(width: VxTokens.space8),
        ],
        Text(
          l10n.functionOfX,
          style: VxType.label.copyWith(color: colors.text2),
        ),
        const SizedBox(width: VxTokens.space8),
        MiniGraph(key: _miniKey, body: widget.body, color: miniColor),
        const SizedBox(width: VxTokens.space12),
        _CardAction(
          actionKey: 'funcCard:graph',
          label: l10n.cardGraph,
          onTap: _onGraph,
        ),
        Text(' · ', style: VxType.label.copyWith(color: colors.text3)),
        _CardAction(
          actionKey: 'funcCard:table',
          label: l10n.cardTable,
          onTap: _onTable,
        ),
      ],
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    required this.actionKey,
    required this.label,
    required this.onTap,
    this.prominent = false,
  });

  final String actionKey;
  final String label;
  final VoidCallback onTap;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return GestureDetector(
      key: ValueKey(actionKey),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: prominent
          ? SizedBox(
              height: 40,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: VxType.label.copyWith(color: colors.signal),
                    ),
                  ),
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: VxTokens.space4),
              child: Text(
                label,
                style: VxType.label.copyWith(color: colors.signal),
              ),
            ),
    );
  }
}

/// Morph flight mini graph → canvas (concept 9.9).
///
/// Own ticker: the flight survives the disposal of the card (area
/// switch) and removes its overlay entry itself.
class _MorphFlight extends StatefulWidget {
  const _MorphFlight({
    required this.from,
    required this.to,
    required this.body,
    required this.color,
    required this.onDone,
  });

  final Rect from;
  final Rect to;
  final MathRow body;
  final Color color;
  final VoidCallback onDone;

  @override
  State<_MorphFlight> createState() => _MorphFlightState();
}

class _MorphFlightState extends State<_MorphFlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: VxMotion.hero,
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = VxMotion.appear.transform(_controller.value);
        final rect = Rect.lerp(widget.from, widget.to, t)!;
        return Positioned.fromRect(
          key: const ValueKey('graphMorphFlight'),
          rect: rect,
          child: IgnorePointer(
            child: FittedBox(
              fit: BoxFit.fill,
              child: MiniGraph(
                body: widget.body,
                color: widget.color,
                size: widget.from.size,
              ),
            ),
          ),
        );
      },
    );
  }
}
