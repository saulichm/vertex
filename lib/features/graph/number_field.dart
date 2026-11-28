import 'package:flutter/material.dart';

import '../../design/colors.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';

/// A labelled number field of a graph sheet (range, point): filled by
/// the numeric keypad, the active one is framed and shows a caret.
class GraphNumberField extends StatelessWidget {
  const GraphNumberField({
    super.key,
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return GestureDetector(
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
            SizedBox(
              width: 52,
              child: Text(
                label,
                style: VxType.body.copyWith(color: colors.text3),
              ),
            ),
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
