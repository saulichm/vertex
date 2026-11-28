import 'package:flutter/material.dart';

import '../colors.dart';
import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';

/// Segmented control for the top bar (concept 4.3).
///
/// Two labels; the active segment gets a `surface3` surface.
class VxSegmented extends StatelessWidget {
  /// Creates a segmented control with exactly two labels.
  const VxSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.horizontalPadding = VxTokens.space16,
  }) : assert(labels.length == 2, 'VxSegmented needs exactly 2 labels');

  /// The two segment labels.
  final List<String> labels;

  /// Index of the active segment (0 or 1).
  final int index;

  /// Called when a segment is tapped.
  final ValueChanged<int> onChanged;

  /// Inner padding of the segments, more compact in the narrow top bar.
  final double horizontalPadding;

  /// Height of the tap area (the visible track is
  /// [VxTokens.segmentHeight] high and centered in it).
  static const double hitHeight = 44;

  static const double _inset = (hitHeight - VxTokens.segmentHeight) / 2;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      container: true,
      label: labels.join(' / '),
      // The track keeps its 32 dp; the segments react on the full
      // [hitHeight] around it (minimum tap target).
      child: SizedBox(
        height: hitHeight,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: _inset),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface2,
                    borderRadius: BorderRadius.circular(VxTokens.radiusDeckKey),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 2; i++)
                    Flexible(
                      child: _Segment(
                        label: labels[i],
                        selected: i == index,
                        onTap: () => onChanged(i),
                        horizontalPadding: horizontalPadding,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.horizontalPadding,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      // The visible text would repeat the label.
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: VxSegmented._inset + 2),
          child: AnimatedContainer(
            duration: VxMotion.fast,
            curve: VxMotion.appear,
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            decoration: BoxDecoration(
              color: selected ? colors.surface3 : Colors.transparent,
              borderRadius: BorderRadius.circular(VxTokens.radiusChip),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VxType.label.copyWith(
                color: selected ? colors.text1 : colors.text2,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
