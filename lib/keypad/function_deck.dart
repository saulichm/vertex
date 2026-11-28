import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/haptics.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../state/key_action.dart';
import '../state/settings.dart';
import 'dispatch.dart';
import 'layout_spec.dart';
import 'letter_picker_state.dart';
import 'pickers.dart';
import 'vx_key.dart';

/// Function deck (concept 6.1, 6.3): 6 columns, paginated horizontally.
///
/// The area always has [VxTokens.deckRows] rows of height [rowHeight]
/// (0.75 × main field key) so nothing shifts when the page changes.
/// Switch by swipe or tab; [onPage] reports both. The letter picker
/// (`STO`/`RCL`) overlays the deck area.
final class FunctionDeck extends ConsumerStatefulWidget {
  const FunctionDeck({
    super.key,
    required this.page,
    required this.onPage,
    required this.rowHeight,
  });

  /// Active page.
  final DeckPage page;

  /// Page change (swipe or tab).
  final ValueChanged<DeckPage> onPage;

  /// Row height (from [KeypadMetrics]).
  final double rowHeight;

  /// Deck height at [rowHeight], the same for all pages.
  static double heightFor(double rowHeight) =>
      VxTokens.deckRows * rowHeight + (VxTokens.deckRows - 1) * VxTokens.keyGap;

  @override
  ConsumerState<FunctionDeck> createState() => _FunctionDeckState();
}

final class _FunctionDeckState extends ConsumerState<FunctionDeck> {
  late final PageController _controller;

  /// A tab tap is paging the deck: the pages passed on the way are not
  /// reported (one settings write, no haptics for a programmatic move).
  bool _paging = false;

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: widget.page.index);
  }

  @override
  void didUpdateWidget(FunctionDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.page != oldWidget.page &&
        _controller.hasClients &&
        _controller.page?.round() != widget.page.index) {
      // Reduced motion: jump immediately instead of paging (concept 9.9).
      if (VxMotion.reducedMotion(context)) {
        _controller.jumpToPage(widget.page.index);
        return;
      }
      _paging = true;
      _controller
          .animateToPage(
            widget.page.index,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          )
          .whenComplete(() => _paging = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _fire(KeyAction action) => dispatchKeyAction(ref, action);

  void _closePicker() {
    VxHaptics.play(VxHaptic.light);
    ref.read(letterPickerProvider.notifier).close();
  }

  @override
  Widget build(BuildContext context) {
    final picker = ref.watch(letterPickerProvider);
    final radix = ref.watch(settingsProvider.select((s) => s.displayBase));
    Widget grid(List<List<KeySpec>> rows) => _DeckGrid(
      rows: rows,
      rowHeight: widget.rowHeight,
      onSpecial: _onSpecial,
      onAction: _fire,
    );
    return SizedBox(
      height: FunctionDeck.heightFor(widget.rowHeight),
      child: Stack(
        children: [
          PageView(
            controller: _controller,
            onPageChanged: (index) {
              if (_paging || index == widget.page.index) return;
              // Swiped: the page snapped (concept 9.10).
              VxHaptics.play(VxHaptic.selection);
              widget.onPage(DeckPage.values[index]);
            },
            children: [
              grid(stdPage),
              grid(sysPage(radix: radix)),
              grid(morePage),
            ],
          ),
          if (picker != null)
            Positioned.fill(
              child: GestureDetector(
                // Do not pass swipes through to the deck.
                onHorizontalDragStart: (_) {},
                behavior: HitTestBehavior.opaque,
                child: LetterPicker(
                  mode: picker,
                  onInsert: (name) {
                    ref.read(letterPickerProvider.notifier).close();
                    _fire(InsertCharAction(name));
                  },
                  onStore: (name) {
                    ref.read(letterPickerProvider.notifier).close();
                    _fire(StoreAsAction(name));
                  },
                  onClose: _closePicker,
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _onSpecial(String id) {
    switch (id) {
      case 'rcl':
        ref.read(letterPickerProvider.notifier).open(LetterPickerMode.insert);
      case 'sto':
        ref.read(letterPickerProvider.notifier).open(LetterPickerMode.store);
      case 'const':
        showConstantsSheet(context);
      case 'mathconst':
        showMathConstantsSheet(context);
    }
  }
}

/// Landscape deck (concept 5.6, 6.6 `landscape`): 5 rows × 6 columns.
///
/// "Basic" always at the top (3 rows), below it the page selected by
/// tab ("Number systems" or "More", 2 rows each). Fills the available
/// height (no fixed key height); the letter picker overlays the deck
/// area as in portrait.
final class LandscapeDeck extends ConsumerStatefulWidget {
  const LandscapeDeck({super.key, required this.page, required this.onPage});

  /// Active page (controls the two bottom rows).
  final DeckPage page;

  /// Page change (tabs only, no swipe).
  final ValueChanged<DeckPage> onPage;

  /// Rows of the bottom page (Number systems and More, two each).
  static const int lowerRows = 2;

  /// Deck rows in total (Std at the top + the bottom page).
  static const int rows = 3 + lowerRows;

  @override
  ConsumerState<LandscapeDeck> createState() => _LandscapeDeckState();
}

final class _LandscapeDeckState extends ConsumerState<LandscapeDeck> {
  void _fire(KeyAction action) => dispatchKeyAction(ref, action);

  @override
  Widget build(BuildContext context) {
    final picker = ref.watch(letterPickerProvider);
    final radix = ref.watch(settingsProvider.select((s) => s.displayBase));
    final lower = switch (widget.page) {
      DeckPage.more => morePage,
      // Std is always at the top; a stored Std page shows Sys below.
      DeckPage.std || DeckPage.sys => sysPage(radix: radix),
    };
    return Stack(
      children: [
        _DeckGrid(
          rows: [...stdPage, ...lower],
          onSpecial: _onSpecial,
          onAction: _fire,
        ),
        if (picker != null)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              child: LetterPicker(
                mode: picker,
                onInsert: (name) {
                  ref.read(letterPickerProvider.notifier).close();
                  _fire(InsertCharAction(name));
                },
                onStore: (name) {
                  ref.read(letterPickerProvider.notifier).close();
                  _fire(StoreAsAction(name));
                },
                onClose: () {
                  VxHaptics.play(VxHaptic.light);
                  ref.read(letterPickerProvider.notifier).close();
                },
              ),
            ),
          ),
      ],
    );
  }

  void _onSpecial(String id) {
    switch (id) {
      case 'rcl':
        ref.read(letterPickerProvider.notifier).open(LetterPickerMode.insert);
      case 'sto':
        ref.read(letterPickerProvider.notifier).open(LetterPickerMode.store);
      case 'const':
        showConstantsSheet(context);
      case 'mathconst':
        showMathConstantsSheet(context);
    }
  }
}

/// Grid of deck rows (keys fire on tap up).
///
/// With [rowHeight] the rows have a fixed height and sit at the top,
/// otherwise they share the available height (landscape).
final class _DeckGrid extends StatelessWidget {
  const _DeckGrid({
    required this.rows,
    required this.onSpecial,
    required this.onAction,
    this.rowHeight,
  });

  final List<List<KeySpec>> rows;
  final ValueChanged<String> onSpecial;
  final void Function(KeyAction action) onAction;
  final double? rowHeight;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var r = 0; r < rows.length; r++) ...[
        if (r > 0) const SizedBox(height: VxTokens.keyGap),
        if (rowHeight case final height?)
          SizedBox(height: height, child: _row(rows[r]))
        else
          Expanded(child: _row(rows[r])),
      ],
    ],
  );

  Widget _row(List<KeySpec> row) => Row(
    children: [
      for (var c = 0; c < row.length; c++) ...[
        if (c > 0) const SizedBox(width: VxTokens.keyGap),
        Expanded(child: _deckKey(row[c])),
      ],
    ],
  );

  Widget _deckKey(KeySpec spec) {
    if (spec.isGap) return const SizedBox.shrink();
    // Action and special ID come from VxKey (main or second function,
    // depending on SHIFT).
    return VxKey(
      key: ValueKey('key:${spec.id}'),
      spec: spec,
      trigger: KeyTrigger.tapUp,
      textStyle: VxType.keyFunction,
      mathFontSize: 17,
      onAction: onAction,
      onSpecial: onSpecial,
    );
  }
}
