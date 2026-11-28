import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/breakpoints.dart';
import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../design/widgets/vx_popover.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/analysis.dart';
import '../../state/graph.dart';
import '../../state/history.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';
import '../shared/graph_canvas_key.dart';
import 'function_list_sheet.dart';
import 'function_sidebar.dart';
import 'graph_canvas.dart';
import 'range_sheet.dart';

/// Graph area (concept 5.2): canvas, floating controls and the
/// function list sheet.
class GraphPage extends ConsumerWidget {
  const GraphPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final landscape = useLandscapeLayout(context);
    final empty = ref.watch(
      workspaceProvider.select((w) => w.functions.isEmpty),
    );
    final contentHeight = ref.watch(functionSheetContentProvider);
    final canvas = Stack(
      children: [
        Positioned.fill(
          child: GraphCanvas(
            key: graphCanvasKey,
            controlsSize: _CanvasControls.reserved,
            // Portrait: the sheet covers the lower part; the standard
            // viewport centers above it (concept 8.2).
            obscuredBottomFor: landscape
                ? null
                : (size) => functionSheetRestingHeight(
                    size.height,
                    empty: empty,
                    contentHeight: contentHeight,
                  ),
          ),
        ),
        const Positioned(
          // The hit areas reach [_CanvasControls.hitMargin] beyond the
          // visible buttons, which stay at the inset.
          top: _CanvasControls.inset - _CanvasControls.hitMargin,
          right: _CanvasControls.inset - _CanvasControls.hitMargin,
          child: _CanvasControls(),
        ),
      ],
    );
    // Landscape (concept 5.6): full canvas, function list as a right
    // sidebar (320 dp, with keypad while editing).
    if (landscape) {
      return Row(
        children: [
          Expanded(child: canvas),
          const FunctionSidebar(),
        ],
      );
    }
    return Stack(
      children: [
        canvas,
        const Positioned.fill(child: _SheetLayer()),
      ],
    );
  }
}

/// Full height for detent measurements; only the sheet catches touches.
class _SheetLayer extends StatelessWidget {
  const _SheetLayer();

  @override
  Widget build(BuildContext context) => const FunctionListSheet();
}

/// Floating controls at the top right (concept 5.2, 36 dp, surface fill).
class _CanvasControls extends ConsumerWidget {
  const _CanvasControls();

  /// Distance from the edge of the canvas.
  static const double inset = VxTokens.space12;

  /// Edge length of a button.
  static const double buttonSize = 36;

  /// Invisible margin around a button: hit area 44 dp.
  static const double hitMargin = 4;

  /// Occupied corner including margin and distance to the point card.
  static const Size reserved = Size(
    inset + 2 * buttonSize + 2 * VxTokens.space8,
    inset + buttonSize + VxTokens.space8,
  );

  void _menu(BuildContext context, WidgetRef ref) {
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    VxPopover.show<void>(
      context: context,
      anchor: anchor,
      builder: (_) => const _OptionsMenu(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ControlButton(
          icon: VxIconKind.home,
          semantic: l10n.graphResetView,
          onTap: () {
            VxHaptics.play(VxHaptic.light);
            ref.read(graphViewportProvider.notifier).reset();
          },
        ),
        // The 8 dp gap between the buttons is their two hit margins.
        _ControlButton(
          icon: VxIconKind.more,
          semantic: l10n.graphOptions,
          onTap: () => _menu(context, ref),
        ),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.semantic,
    required this.onTap,
  });

  final VxIconKind icon;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      label: semantic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(_CanvasControls.hitMargin),
          child: Container(
            width: _CanvasControls.buttonSize,
            height: _CanvasControls.buttonSize,
            decoration: BoxDecoration(
              color: colors.surface1,
              borderRadius: BorderRadius.circular(VxTokens.radiusDeckKey),
              border: Border.all(color: colors.hairline),
            ),
            child: VxIcon(icon, size: 20, color: colors.text1),
          ),
        ),
      ),
    );
  }
}

/// "⋯" menu (concept 5.2).
class _OptionsMenu extends ConsumerStatefulWidget {
  const _OptionsMenu();

  @override
  ConsumerState<_OptionsMenu> createState() => _OptionsMenuState();
}

class _OptionsMenuState extends ConsumerState<_OptionsMenu> {
  /// Fits all visible functions (auto-fit, concept 8.2).
  ///
  /// Reads everything before the pop (afterwards the state is
  /// disposed); the commit runs through the long-lived container. A
  /// failed analysis arrives as `null` like "nothing to fit"
  /// ([autoFitViewport] logs it and does not throw): the view stays.
  void _fitAll() {
    final container = ProviderScope.containerOf(context);
    final workspace = container.read(workspaceProvider);
    final functions = workspace.functions;
    final size = container.read(graphCanvasSizeProvider);
    final angleMode = container.read(settingsProvider).angleMode;
    final ans = container.read(historyProvider).ans;
    Navigator.of(context).pop();
    VxHaptics.play(VxHaptic.light);
    autoFitViewport(
      bodies: {
        for (final entry in workspace.functions.entries)
          entry.key: entry.value.body,
      },
      names: {
        for (final entry in workspace.functions.entries)
          if (entry.value.visible) entry.key,
      },
      variables: {
        for (final entry in workspace.variables.entries)
          entry.key: entry.value.value,
      },
      angleMode: angleMode,
      ans: ans,
      size: size,
      obscuredBottom: () => container.read(graphObscuredBottomProvider),
      run: container.read(analysisRunnerProvider),
    ).then((viewport) {
      // Functions changed while the isolate ran: the fit is outdated.
      if (!identical(container.read(workspaceProvider).functions, functions)) {
        return;
      }
      if (viewport != null) {
        container.read(graphViewportProvider.notifier).setViewport(viewport);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final graph = ref.watch(settingsProvider.select((s) => s.graph));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ActionRow(label: l10n.graphFitAll, onTap: _fitAll),
        _CheckRow(
          label: l10n.graphMenuGrid,
          checked: graph.showGrid,
          onTap: () =>
              ref.read(settingsProvider.notifier).setShowGrid(!graph.showGrid),
        ),
        _CheckRow(
          label: l10n.graphMenuLabels,
          checked: graph.showLabels,
          onTap: () => ref
              .read(settingsProvider.notifier)
              .setShowLabels(!graph.showLabels),
        ),
        _ActionRow(
          label: l10n.graphMenuRange,
          onTap: () {
            Navigator.of(context).pop();
            showRangeSheet(context, ref);
          },
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
              child: Text(
                label,
                style: VxType.body.copyWith(color: colors.text1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      // A menu item that is on or off: announced with its state.
      button: true,
      checked: checked,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: VxType.body.copyWith(color: colors.text1),
                  ),
                ),
                if (checked)
                  VxIcon(VxIconKind.check, size: 18, color: colors.text2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
