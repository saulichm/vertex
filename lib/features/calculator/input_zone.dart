import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart' show MathError;

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../l10n/src/app_localizations.dart';
import '../../math_editor/math_editor_view.dart';
import '../../state/editor_events.dart';
import '../../state/editor_notifier.dart';
import '../../state/history.dart';
import '../../state/preview.dart';
import '../shared/error_messages.dart';
import 'function_card.dart';
import 'history_stream.dart';

/// Shared display for input and confirmed calculation.
/// The result only appears after = on a reserved second line.
final class InputZone extends ConsumerWidget {
  const InputZone({super.key});

  /// Line for error messages and definition hints.
  static const double _hintHeight =
      VxTokens.functionPreviewHeight - VxTokens.displayLineMinHeight;

  /// Line of the calculation plus line of the result.
  static const double _linesHeight = 2 * VxTokens.displayLineMinHeight;

  /// Height in every state as long as the calculation fits: input or
  /// calculation, result or graph preview, hint. A high input (fraction)
  /// first takes the room of the lines that are empty; only what does
  /// not fit there makes the zone higher.
  static const double baselineHeight = _linesHeight + _hintHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final current = ref.watch(currentCalcProvider);
    final empty = ref.watch(
      calculatorEditorProvider.select((s) => s.root.isEmpty),
    );
    final preview = ref.watch(
      livePreviewProvider.select(
        (preview) => preview is PreviewResult ? const PreviewHidden() : preview,
      ),
    );
    final error = ref.watch(commitErrorProvider);
    final currentFunction =
        current != null && empty && current.kind == HistoryKind.function;
    final functionInput =
        (current == null || !empty) &&
            error == null &&
            preview is PreviewFunction
        ? preview.input
        : null;
    final hint = error != null
        ? _ErrorBar(error: error)
        : switch (preview) {
            PreviewDefines(:final name, :final isFunction) => Text(
              isFunction
                  ? AppLocalizations.of(context).previewDefinesFunc(name)
                  : AppLocalizations.of(context).previewDefinesVar(name),
              style: VxType.label.copyWith(color: colors.text2),
            ),
            _ => const SizedBox.shrink(),
          };
    final hintLine = SizedBox(
      height: _hintHeight,
      child: Align(alignment: Alignment.centerLeft, child: hint),
    );
    final List<Widget> children;
    if (current != null && empty) {
      children = [
        if (currentFunction)
          const CurrentCalcDisplay()
        // Without a message the calculation may use the hint line too.
        else if (error == null)
          const _Reserved(height: baselineHeight, child: CurrentCalcDisplay())
        else ...[
          const _Reserved(height: _linesHeight, child: CurrentCalcDisplay()),
          hintLine,
        ],
      ];
    } else {
      final input = ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: VxTokens.displayLineMinHeight,
        ),
        child: Align(
          alignment: Alignment.centerRight,
          child: MathEditorView(rightAligned: true, shrinkToFit: false),
        ),
      );
      children = functionInput != null
          ? [input, FunctionCard(body: functionInput, preview: true)]
          // The result line is empty while typing: a high input
          // (fraction) grows into it instead of making the display
          // higher.
          : [_Reserved(height: _linesHeight, child: input), hintLine];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// Keeps [height] for [child] at the top; only a higher [child] makes it
/// higher.
final class _Reserved extends StatelessWidget {
  const _Reserved({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: height),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [child],
    ),
  );
}

/// Error message below the input (error color, 15 pt, concept 6.5).
final class _ErrorBar extends StatelessWidget {
  const _ErrorBar({required this.error});

  final MathError error;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final message = errorMessage(AppLocalizations.of(context), error);
    // Live region: the message is read out when it appears.
    final bar = Semantics(
      container: true,
      liveRegion: true,
      label: message,
      excludeSemantics: true,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          message,
          style: const TextStyle(
            fontFamily: VxType.fontFamily,
            fontSize: 15,
          ).copyWith(color: colors.error),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    if (VxMotion.reducedMotion(context)) return bar;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: VxMotion.base,
      curve: VxMotion.appear,
      builder: (context, t, child) => Opacity(
        opacity: t,
        // The first frame is transparent; the message must still be
        // announced.
        alwaysIncludeSemantics: true,
        child: Transform.translate(
          offset: Offset(0, -4 * (1 - t)),
          child: child,
        ),
      ),
      child: bar,
    );
  }
}
