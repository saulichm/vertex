import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/region.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../keypad/layout_spec.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/deck_page.dart';
import '../../state/preview.dart';
import '../../state/settings.dart';

/// `true` when the conversion is visible: on the Sys page or in a
/// number system other than DEC.
final basePanelVisibleProvider = Provider<bool>((ref) {
  return ref.watch(settingsProvider.select((s) => s.displayBase != 10)) ||
      ref.watch(deckPageProvider) == DeckPage.sys.index;
});

/// Number system conversion: the current value additionally in the
/// three other systems (like the programmer mode of well-known
/// calculators).
///
/// The value follows the input while typing and is otherwise the result
/// confirmed with =. The selected system
/// is missing from the list: it is already shown above as input or
/// result, and three rows fit without smaller keys (concept 9.4). A tap
/// on a row selects that system, a long press copies the value.
final class BaseConversionPanel extends ConsumerWidget {
  const BaseConversionPanel({super.key});

  /// Order of the rows (like the keys of the Sys page).
  static const List<int> bases = [16, 10, 8, 2];

  /// Longest binary representation (bits) that is still displayed.
  static const int maxBinaryBits = 64;

  /// Longest representation (bits) for HEX/OCT.
  static const int maxBits = 256;

  /// Height of the panel for [textScaler]. It always shows every system
  /// except the selected one, whether it is visible or not, so the
  /// height does not depend on the value.
  static double heightFor(TextScaler textScaler) =>
      (bases.length - 1) * _BaseRow.heightFor(textScaler);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(basePanelVisibleProvider);
    final value = ref.watch(baseConversionValueProvider);
    final settings = ref.watch(numberSettingsProvider);
    final locale = regionLocaleOf(context);
    final l10n = AppLocalizations.of(context);
    return Padding(
      key: const ValueKey('basePanel'),
      padding: const EdgeInsets.symmetric(horizontal: VxTokens.space16),
      child: Visibility(
        visible: visible,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final base in bases)
              if (base != settings.displayBase)
                _BaseRow(
                  base: base,
                  text: value == null
                      ? null
                      : baseDigits(
                          value,
                          base,
                          decimal: displayFormat(settings, locale, radix: 10),
                          notInteger: l10n.baseNotInteger,
                          tooLong: l10n.baseTooLong,
                        ),
                ),
          ],
        ),
      ),
    );
  }

  /// [value] in [base] as display text (grouped, without `=`).
  ///
  /// Decimal follows the format settings [decimal]; otherwise integers
  /// only (else [notInteger]) in groups of four (octal: three), sign `−`
  /// and the limit [maxBits] or [maxBinaryBits] (else [tooLong]).
  static String baseDigits(
    Value value,
    int base, {
    required FormatSettings decimal,
    required String notInteger,
    required String tooLong,
  }) {
    if (base == 10) {
      final f = Formatter.format(value, decimal);
      final text = f.toDisplayString(
        separator: decimal.separator,
        grouping: decimal.grouping,
        includeEquality: false,
      );
      return f.isExact ? text : '≈ $text';
    }
    final n = value is RationalValue && value.isInteger ? value.num : null;
    if (n == null) return notInteger;
    final bits = n.abs().bitLength;
    if (bits > (base == 2 ? maxBinaryBits : maxBits)) return tooLong;
    final digits = n.abs().toRadixString(base).toUpperCase();
    final group = base == 8 ? 3 : 4;
    final buf = StringBuffer(n.isNegative ? '−' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % group == 0) buf.write('\u2009');
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}

/// One row of the conversion: abbreviation and digits.
final class _BaseRow extends ConsumerWidget {
  const _BaseRow({required this.base, this.text});

  final int base;

  /// Digits (`null` = no value, the row stays empty).
  final String? text;

  /// Line height of both texts at the standard text size.
  static const double _lineHeight = 18;
  static const double _digitSize = 14;
  static const double _margin = 1;

  /// Height of a row: the higher of the two lines plus the margins.
  static double heightFor(TextScaler textScaler) {
    final nameSize = VxType.caption.fontSize!;
    return 2 * _margin +
        math.max(
          textScaler.scale(nameSize) * _lineHeight / nameSize,
          textScaler.scale(_digitSize) * _lineHeight / _digitSize,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final name = switch (base) {
      16 => l10n.speechBase16,
      8 => l10n.speechBase8,
      2 => l10n.speechBase2,
      _ => l10n.speechBase10,
    };
    final text = this.text;
    final style = VxType.label.copyWith(
      fontSize: _digitSize,
      height: _lineHeight / _digitSize,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: colors.text2,
    );
    void select() {
      VxHaptics.play(VxHaptic.selection);
      ref.read(settingsProvider.notifier).setDisplayBase(base);
    }

    Future<void> copy() async {
      if (text == null) return;
      VxHaptics.play(VxHaptic.medium);
      await Clipboard.setData(
        ClipboardData(text: text.replaceAll('\u2009', '')),
      );
      if (context.mounted) VxSnackbar.show(context, text: l10n.copiedToast);
    }

    return Semantics(
      button: true,
      label: text == null ? name : '$name: $text',
      excludeSemantics: true,
      // Custom actions: `excludeSemantics` discards those of the detector.
      onTap: select,
      onLongPress: text == null ? null : copy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: select,
        onLongPress: text == null ? null : copy,
        child: Container(
          height: heightFor(MediaQuery.textScalerOf(context)),
          padding: const EdgeInsets.symmetric(vertical: _margin),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  switch (base) {
                    16 => 'HEX',
                    8 => 'OCT',
                    2 => 'BIN',
                    _ => 'DEC',
                  },
                  style: VxType.caption.copyWith(
                    height: _lineHeight / VxType.caption.fontSize!,
                    fontWeight: FontWeight.w500,
                    color: colors.text2,
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Text(
                    text ?? '',
                    style: style,
                    textAlign: TextAlign.right,
                    softWrap: false,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
