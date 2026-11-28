import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/breakpoints.dart';
import '../../design/colors.dart';
import '../../design/haptics.dart';
import '../../design/region.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_snackbar.dart';
import '../../keypad/function_deck.dart';
import '../../keypad/vertex_keypad.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/editor_events.dart';
import '../../state/settings.dart';
import '../../state/workspace.dart';
import 'base_panel.dart';
import 'commit_flight.dart';
import 'history_sheet.dart';
import 'history_stream.dart';
import 'input_zone.dart';

/// Main calculator screen (concept 5.1).
///
/// History button at the top, input zone, keypad. The history opens as
/// a sheet; only the phone in landscape shows it in place, in the column
/// beside the keypad. The keypad is always visible.
final class CalculatorPage extends ConsumerStatefulWidget {
  /// Creates the calculator area.
  const CalculatorPage({super.key});

  @override
  ConsumerState<CalculatorPage> createState() => _CalculatorPageState();
}

final class _CalculatorPageState extends ConsumerState<CalculatorPage> {
  final GlobalKey _inputKey = GlobalKey();

  /// History visible beside the keypad (phone in landscape only).
  bool _historyVisible = false;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    ref.listen<OverrideInfo?>(overrideEventProvider, (_, info) {
      if (info == null) return;
      _showOverrideSnack(info);
      ref.read(overrideEventProvider.notifier).clear();
    });
    ref.listen<String?>(tipEventProvider, (_, tip) {
      if (tip == null) return;
      if (tip == TipIds.supExit) {
        _showSnack(AppLocalizations.of(context).tipSupExit);
      }
      ref.read(tipEventProvider.notifier).clear();
    });
    ref.listen<Value?>(announceEventProvider, (_, value) {
      if (value == null) return;
      _announceResult(value);
      ref.read(announceEventProvider.notifier).clear();
    });
    return CommitFlight(
      inputKey: _inputKey,
      child: useLandscapeLayout(context)
          ? _landscape(colors)
          : _portrait(colors),
    );
  }

  /// Portrait: history button, input, keypad.
  ///
  /// The keypad has fixed dimensions from [KeypadMetrics] and sits at the
  /// bottom; the display (current calculation, input) sits directly above
  /// it, the history button at the top. Free height in between belongs
  /// to the display ([_PortraitLayout]). What the display shows never
  /// changes the keypad.
  Widget _portrait(VxColors colors) {
    final basePanel = ref.watch(basePanelVisibleProvider);
    return Builder(
      builder: (context) {
        // Expanded: narrow calculator segment (420–480 dp) with the
        // landscape deck 5×6 (concept 5.7), proportional rows instead of
        // fixed heights so flat expanded areas fit as well.
        final expanded = useExpandedLayout(context);
        final keypad = expanded
            ? const VertexKeypad.landscape()
            : const VertexKeypad.full();
        final header = _HistoryToggle(
          expanded: false,
          hitHeight: _HistoryToggle.height + _PortraitLayout.toggleOverlap,
          onTap: () => showHistorySheet(context),
        );
        final inputHeight = _inputPadding.vertical + InputZone.baselineHeight;
        final panelHeight = BaseConversionPanel.heightFor(
          MediaQuery.textScalerOf(context),
        );
        final display = LayoutBuilder(
          builder: (context, constraints) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: constraints.maxWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The conversion keeps its room while it is hidden, so
                  // the keys do not move when the page changes. Until
                  // then a high input (fraction) grows into that room.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: basePanel ? 0 : inputHeight + panelHeight,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: _inputPadding,
                          child: InputZone(key: _inputKey),
                        ),
                        if (basePanel) const BaseConversionPanel(),
                      ],
                    ),
                  ),
                  const SizedBox(height: _displayGap),
                ],
              ),
            ),
          ),
        );
        return CustomMultiChildLayout(
          delegate: _PortraitLayout(
            proportionalKeypad: expanded,
            keypadFloor: expanded ? _expandedKeypadFloor : 0,
            displayBaseline: inputHeight + panelHeight + _displayGap,
          ),
          children: [
            LayoutId(id: _Slot.header, child: header),
            LayoutId(id: _Slot.display, child: display),
            LayoutId(
              id: _Slot.keypad,
              child: Padding(
                padding: const EdgeInsets.only(bottom: _keypadInset),
                child: keypad,
              ),
            ),
          ],
        );
      },
    );
  }

  /// Expanded keypad with (almost) empty rows: margin, toolbar, gaps and
  /// the deck gaps, which need their share at deck : main field =
  /// [LandscapeDeck.rows] : 4, plus 2 dp per deck row. Less would
  /// overflow.
  static const double _expandedKeypadFloor =
      _keypadInset +
      VxTokens.toolbarHeight +
      2 * VxTokens.keyGap +
      ((LandscapeDeck.rows - 1) * VxTokens.keyGap + LandscapeDeck.rows * 2) *
          (LandscapeDeck.rows + 4) /
          LandscapeDeck.rows;

  /// Landscape (concept 5.6): display on the left (40 %), keypad with
  /// the extended deck on the right.
  Widget _landscape(VxColors colors) {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Column(
            children: [
              if (_historyVisible) ...[
                const Expanded(child: HistoryStream()),
                Divider(height: 1, thickness: 1, color: colors.hairline),
              ],
              Flexible(
                flex: _historyVisible ? 1 : 3,
                child: LayoutBuilder(
                  builder: (context, constraints) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _HistoryToggle(
                            expanded: _historyVisible,
                            onTap: () => setState(
                              () => _historyVisible = !_historyVisible,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: InputZone(key: _inputKey),
                          ),
                          const BaseConversionPanel(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(width: 1, color: colors.hairline),
        const Expanded(
          flex: 3,
          child: Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: VertexKeypad.landscape(),
          ),
        ),
      ],
    );
  }

  /// Snackbar on overwrite: "`a` updated (was 3)" + undo.
  void _showOverrideSnack(OverrideInfo info) {
    final l10n = AppLocalizations.of(context);
    final previous = info.variable;
    final text = previous == null
        ? l10n.snackOverrideFunc(info.name)
        : l10n.snackOverrideVar(info.name, _plain(previous.value));
    // The snackbar outlives this page: undo must not use its `ref`.
    final container = ProviderScope.containerOf(context, listen: false);
    VxSnackbar.show(
      context,
      text: text,
      actionLabel: l10n.actionUndo,
      onAction: () {
        VxHaptics.play(VxHaptic.light);
        container
            .read(workspaceProvider.notifier)
            .restoreDefinition(
              info.name,
              variable: info.variable,
              function: info.function,
            );
      },
    );
  }

  void _showSnack(String text) {
    VxSnackbar.show(context, text: text);
  }

  /// Announces the commit result through the live region (10.13),
  /// formatted as displayed.
  void _announceResult(Value value) {
    final settings = ref.read(settingsProvider);
    final locale = regionLocaleOf(context);
    final text =
        Formatter.format(
          value,
          displayFormat(settings, locale, radix: 10),
        ).toDisplayString(
          separator: resolveSeparator(settings, locale),
          grouping: settings.digitGrouping,
        );
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        text,
        Directionality.of(context),
      ),
    );
  }

  /// Single-line value without `=`/`≈` (snackbar).
  String _plain(Value value) {
    final settings = ref.read(settingsProvider);
    final locale = regionLocaleOf(context);
    return Formatter.format(
      value,
      displayFormat(settings, locale),
    ).toDisplayString(
      separator: resolveSeparator(settings, locale),
      grouping: settings.digitGrouping,
      includeEquality: false,
    );
  }
}

/// Distance of the keypad from the bottom edge.
const double _keypadInset = 8;

/// Margin around the input zone in portrait.
const EdgeInsets _inputPadding = EdgeInsets.fromLTRB(16, 12, 16, 4);

/// Distance of the display from the keypad in portrait.
const double _displayGap = VxTokens.space8;

/// Areas of the portrait layout.
enum _Slot { header, display, keypad }

/// Portrait split (concept 9.4).
///
/// History button ([_Slot.header]) at the top, the keypad at the
/// bottom, the display directly above the keypad.
///
/// The keypad height follows from the page size and [displayBaseline]
/// alone, never from what the display shows: typing must not move or
/// resize the keys. The full keypad gets at most as much height as
/// leaves the display its baseline and at least
/// [VxTokens.displayMinHeight], and does not grow into
/// [VxTokens.displayPreferredHeight] as long as its keys stay at least
/// [VxTokens.keyMinHeight] high. Above the baseline it leaves
/// [VxTokens.displayHeadroom] free, as far as its keys keep
/// [VxTokens.keyMinHeight]. If the height is not enough for keys of
/// [VxTokens.keyCompactHeight] (small phones), the display gives up
/// height down to its minimum.
///
/// The display gets the height the keypad leaves. A display higher than
/// its baseline (fractions in the input) grows into the headroom below
/// the button, so nothing moves or shrinks; only beyond that it is
/// scaled down.
///
/// [proportionalKeypad] (expanded) fills the free space with
/// proportional rows. The display always leaves it [keypadFloor].
final class _PortraitLayout extends MultiChildLayoutDelegate {
  _PortraitLayout({
    required this.proportionalKeypad,
    required this.keypadFloor,
    required this.displayBaseline,
  });

  /// Keypad with proportional rows (fills the assigned height).
  final bool proportionalKeypad;

  /// Height the display leaves to the keypad in any case.
  final double keypadFloor;

  /// Height of the display while every calculation fits its line.
  final double displayBaseline;

  /// Part of the history toggle's tap area that overlaps the display
  /// (the row is 28 dp high, the tap area 44 dp).
  static const double toggleOverlap = 16;

  @override
  void performLayout(Size size) {
    BoxConstraints upTo(double height) => BoxConstraints(
      minWidth: size.width,
      maxWidth: size.width,
      maxHeight: math.max(0.0, height),
    );
    // The toggle's tap area reaches [toggleOverlap] below its row; this
    // part overlaps the display (which is hit-tested first) instead of
    // taking height from it.
    final headerHeight =
        layoutChild(_Slot.header, upTo(size.height)).height - toggleOverlap;
    final double keypadHeight;
    if (proportionalKeypad) {
      // The display claims its baseline and the headroom, the keypad
      // everything else.
      final room = math.min(
        displayBaseline + VxTokens.displayHeadroom,
        math.max(0.0, size.height - headerHeight - keypadFloor),
      );
      keypadHeight = math.max(0.0, size.height - headerHeight - room);
      layoutChild(
        _Slot.keypad,
        BoxConstraints.tight(Size(size.width, keypadHeight)),
      );
    } else {
      // Small phones: the display gives up height (it scales) until the
      // keys reach [VxTokens.keyCompactHeight], but together with the
      // toggle it keeps [VxTokens.displayMinHeight].
      final compactKeypad =
          KeypadMetrics.heightFor(VxTokens.keyCompactHeight) + _keypadInset;
      final baseline = math.min(
        displayBaseline,
        math.max(
          size.height - headerHeight - compactKeypad,
          VxTokens.displayMinHeight - headerHeight,
        ),
      );
      // Headroom for high calculations, as far as the keys keep their
      // regular minimum height.
      final regularKeypad =
          KeypadMetrics.heightFor(VxTokens.keyMinHeight) + _keypadInset;
      final headroom =
          (size.height - headerHeight - displayBaseline - regularKeypad).clamp(
            0.0,
            VxTokens.displayHeadroom,
          );
      // Hard limit: display baseline with headroom and minimum heights.
      final reserved = math.max(
        headerHeight + baseline + headroom,
        VxTokens.displayMinHeight,
      );
      // Soft limit: preferred display height, as long as u ≥ minimum.
      final preferred = math.max(
        size.height - VxTokens.displayPreferredHeight,
        regularKeypad,
      );
      keypadHeight = layoutChild(
        _Slot.keypad,
        upTo(math.min(size.height - reserved, preferred)),
      ).height;
    }
    final display = layoutChild(
      _Slot.display,
      upTo(size.height - headerHeight - keypadHeight),
    );
    positionChild(_Slot.header, Offset.zero);
    final keypadTop = size.height - keypadHeight;
    positionChild(_Slot.display, Offset(0, keypadTop - display.height));
    positionChild(_Slot.keypad, Offset(0, keypadTop));
  }

  @override
  bool shouldRelayout(_PortraitLayout oldDelegate) =>
      oldDelegate.proportionalKeypad != proportionalKeypad ||
      oldDelegate.keypadFloor != keypadFloor ||
      oldDelegate.displayBaseline != displayBaseline;
}

/// Narrow history button above the input.
///
/// In portrait a tap opens the history as a sheet. In landscape it
/// shows or hides the history above ([expanded]); the arrow shows
/// where its edge moves.
final class _HistoryToggle extends StatelessWidget {
  const _HistoryToggle({
    required this.expanded,
    required this.onTap,
    this.hitHeight = height,
  });

  /// Visible height of the row.
  static const double height = 28;

  /// Height of the tap area; what exceeds [height] lies below the row.
  final double hitHeight;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    final label = expanded ? l10n.historyHide : l10n.historyShow;
    void activate() {
      VxHaptics.play(VxHaptic.selection);
      onTap();
    }

    // One node with a tap action: screen readers can toggle, and the
    // arrow glyph of the visible text is not read out.
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: activate,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: activate,
        // A finger often slides a little or pulls at the row: a drag
        // that starts here toggles as well.
        onPanEnd: (_) => activate(),
        child: SizedBox(
          height: hitHeight,
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: height,
              child: Center(
                child: Text(
                  expanded ? '$label ▾' : '$label ▴',
                  style: VxType.label.copyWith(color: colors.text2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
