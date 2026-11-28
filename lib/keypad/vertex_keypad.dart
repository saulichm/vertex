import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/region.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../state/active_editors.dart';
import '../state/deck_page.dart';
import '../state/key_action.dart';
import '../state/settings.dart';
import 'dispatch.dart';
import 'function_deck.dart';
import 'key_toolbar.dart';
import 'layout_spec.dart';
import 'mounted_keypads.dart';
import 'vx_key.dart';

/// Keypad configuration (concept 6.6).
enum KeypadVariant {
  /// Full keypad (calculator, editors).
  full,

  /// Numeric (table, graph range): no deck, `Ans` disabled, `=` becomes
  /// `✓` and calls [VertexKeypad.onConfirm].
  numeric,

  /// Landscape (concept 5.6, 6.6): deck 6×6, proportional rows.
  landscape,
}

/// Key dimensions of the full keypad (concept 9.4): everything from one
/// unit u.
///
/// u is the main field key height: key width × [VxTokens.keyAspect],
/// clamped to [VxTokens.keyMinHeight]–[VxTokens.keyMaxHeight]. Deck
/// rows are [VxTokens.deckKeyRatio] × u high; the deck always has
/// [VxTokens.deckRows] rows so the height stays when the page changes.
/// If the height is not enough, u shrinks until the keypad fits.
final class KeypadMetrics {
  const KeypadMetrics._(this.unit);

  /// Dimensions for [width] (width incl. margin) and at most [maxHeight].
  factory KeypadMetrics.fit({
    required double width,
    double maxHeight = double.infinity,
  }) {
    final inner = math.min(width, maxWidth) - 2 * padding;
    final keyWidth = (inner - 4 * VxTokens.keyGap) / 5;
    final ideal = (keyWidth * VxTokens.keyAspect).clamp(
      VxTokens.keyMinHeight,
      VxTokens.keyMaxHeight,
    );
    final fit = (maxHeight - _chrome) / _units;
    return KeypadMetrics._(math.max(0, math.min(ideal, fit)));
  }

  /// Maximum keypad width (centered).
  static const double maxWidth = 560;

  /// Side margin of the keypad.
  static const double padding = VxTokens.space12;

  /// Toolbar and gaps: below the toolbar, in the deck, below the deck,
  /// in the main field.
  static const double _chrome =
      VxTokens.toolbarHeight + (VxTokens.deckRows + 4) * VxTokens.keyGap;

  /// Height in multiples of u (4 main field rows + deck rows).
  static const double _units = 4 + VxTokens.deckRows * VxTokens.deckKeyRatio;

  /// Keypad height for main field keys of height [unit].
  static double heightFor(double unit) => _chrome + _units * unit;

  /// Main field key height u.
  final double unit;

  /// Deck row height.
  double get deckRowHeight => unit * VxTokens.deckKeyRatio;

  /// Main field height (4 rows).
  double get mainFieldHeight => 4 * unit + 3 * VxTokens.keyGap;

  /// Total height (toolbar, deck, main field).
  double get height => heightFor(unit);
}

/// Presence of the keypad around [child] in the tree: while it is
/// mounted it holds the hardware keyboard for [target]
/// ([ActiveEditors]) and is known to [MountedKeypads].
class _KeypadPresence extends ConsumerStatefulWidget {
  const _KeypadPresence({required this.target, required this.child});

  final EditorTarget target;
  final Widget child;

  @override
  ConsumerState<_KeypadPresence> createState() => _KeypadPresenceState();
}

class _KeypadPresenceState extends ConsumerState<_KeypadPresence> {
  late final ActiveEditors _editors;
  late final MountedKeypads _keypads;
  EditorClaim? _claim;
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    _editors = ref.read(activeEditorsProvider);
    _keypads = ref.read(mountedKeypadsProvider)..add(context);
    _take();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(_KeypadPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      _drop();
      _take();
    }
  }

  @override
  void dispose() {
    _drop();
    _keypads.remove(context);
    super.dispose();
  }

  void _take() {
    // The calculator is the editor that is active without a claim.
    if (widget.target == EditorTarget.calculator) return;
    _claim = _editors.claim(widget.target)..isReachable = _reachable;
  }

  void _drop() {
    final claim = _claim;
    if (claim != null) _editors.release(claim);
    _claim = null;
  }

  /// `true` while the keypad can be used: its route is on top and it is
  /// not on a hidden page (the pages of the app shell stay in the tree,
  /// offstage, while the other one shows).
  bool _reachable() {
    if (!mounted || !(_route?.isCurrent ?? true)) return false;
    for (
      RenderObject? node = context.findRenderObject();
      node != null;
      node = node.parent
    ) {
      if (node is RenderOffstage && node.offstage) return false;
      if (node is RenderIgnorePointer && node.ignoring) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The Vertex keypad: toolbar, function deck, main field (chapter 6).
///
/// One component in all contexts; [KeypadVariant.numeric] hides the
/// deck and disables `Ans`. Its keys type into [target], the editor of
/// the host ([EditorScope]). At most 560 dp wide, centered. The full
/// keypad only takes its height from [KeypadMetrics] and sits at the
/// bottom; surplus height stays free above it. Collapsed ([collapsed]),
/// only the toolbar remains (concept 5.1).
final class VertexKeypad extends ConsumerWidget {
  /// Full keypad.
  const VertexKeypad.full({
    super.key,
    this.target = EditorTarget.calculator,
    this.collapsed = false,
    this.onSelectDeck,
  }) : variant = KeypadVariant.full,
       onConfirm = null;

  /// Numeric variant (M7: table, graph range).
  const VertexKeypad.numeric({super.key, required this.target, this.onConfirm})
    : variant = KeypadVariant.numeric,
      collapsed = false,
      onSelectDeck = null;

  /// Landscape variant (concept 5.6, also expanded 5.7).
  const VertexKeypad.landscape({
    super.key,
    this.target = EditorTarget.calculator,
    this.collapsed = false,
    this.onSelectDeck,
  }) : variant = KeypadVariant.landscape,
       onConfirm = null;

  /// Configuration.
  final KeypadVariant variant;

  /// Editor that the keys type into.
  final EditorTarget target;

  /// Collapsed: toolbar only (full variant).
  final bool collapsed;

  /// Function page selected (the host expands a collapsed keypad).
  final VoidCallback? onSelectDeck;

  /// Confirm of the numeric variant (`✓`).
  final VoidCallback? onConfirm;

  /// Key labels do not follow the system text size (concept 9.3): the
  /// key size is fixed, and painted math labels cannot scale either.
  @override
  Widget build(BuildContext context, WidgetRef ref) => _KeypadPresence(
    target: target,
    child: EditorScope(
      target: target,
      child: MediaQuery.withNoTextScaling(child: _keypad(context, ref)),
    ),
  );

  Widget _keypad(BuildContext context, WidgetRef ref) {
    // Only what the keypad shows: other settings (tips, graph viewport,
    // format) must not rebuild every key.
    ref.watch(settingsProvider.select((s) => (s.displayBase, s.separator)));
    final settings = ref.read(settingsProvider);
    final full = variant != KeypadVariant.numeric;
    final page = DeckPage.values[ref.watch(deckPageProvider)];
    final separator = resolveSeparator(settings, regionLocaleOf(context));
    final rows = mainFieldSpec(
      separator: separator,
      xEnabled: full,
      confirmKey: !full,
      // In the function and definition editors `=` accepts the input.
      doneKey: full && target != EditorTarget.calculator,
      // Numeric fields (range, table) stay decimal.
      radix: full ? settings.displayBase : 10,
    );
    final landscape = variant == KeypadVariant.landscape;
    final toolbar = SizedBox(
      height: VxTokens.toolbarHeight,
      child: KeyToolbar(
        // Landscape: a stored Std shows Sys below (including the underline).
        page: landscape && page == DeckPage.std ? DeckPage.sys : page,
        showTabs: full,
        editing: full,
        // Landscape: Std is fixed at the top, tabs only switch the bottom.
        tabs: landscape ? const [DeckPage.sys, DeckPage.more] : DeckPage.values,
        onPage: (p) {
          ref.read(deckPageProvider.notifier).show(p.index);
          onSelectDeck?.call();
        },
      ),
    );
    if (landscape) return _landscape(ref, toolbar, page, rows);
    if (!full) return _numeric(ref, toolbar, rows);
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = KeypadMetrics.fit(
          width: constraints.maxWidth,
          maxHeight: constraints.maxHeight,
        );
        return Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: KeypadMetrics.maxWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KeypadMetrics.padding,
              ),
              child: KeypadKeys(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    toolbar,
                    if (!collapsed) ...[
                      const SizedBox(height: VxTokens.keyGap),
                      FunctionDeck(
                        page: page,
                        rowHeight: metrics.deckRowHeight,
                        onPage: (p) =>
                            ref.read(deckPageProvider.notifier).show(p.index),
                      ),
                      const SizedBox(height: VxTokens.keyGap),
                      SizedBox(
                        height: metrics.mainFieldHeight,
                        child: _mainField(ref, rows),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Numeric: toolbar and main field, which fills the available height.
  Widget _numeric(WidgetRef ref, Widget toolbar, List<List<KeySpec>> rows) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: KeypadMetrics.maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KeypadMetrics.padding,
          ),
          child: Column(
            children: [
              toolbar,
              const SizedBox(height: VxTokens.keyGap),
              Expanded(child: _mainField(ref, rows)),
            ],
          ),
        ),
      ),
    );
  }

  /// Landscape: toolbar, deck 6×6, main field 4×5 (concept 5.6).
  ///
  /// Proportional flexes instead of fixed heights: fits any landscape
  /// height without overflow.
  Widget _landscape(
    WidgetRef ref,
    Widget toolbar,
    DeckPage page,
    List<List<KeySpec>> rows,
  ) {
    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: VxTokens.space12),
        child: toolbar,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VxTokens.space12),
      child: Column(
        children: [
          toolbar,
          const SizedBox(height: VxTokens.keyGap),
          // 6 deck rows : 4 main field rows (rows of equal height).
          Expanded(
            flex: LandscapeDeck.rows,
            child: LandscapeDeck(
              page: page,
              onPage: (p) => ref.read(deckPageProvider.notifier).show(p.index),
            ),
          ),
          const SizedBox(height: VxTokens.keyGap),
          Expanded(flex: 4, child: _mainField(ref, rows)),
        ],
      ),
    );
  }

  /// Main field grid (4×5, fills the available height).
  Widget _mainField(WidgetRef ref, List<List<KeySpec>> rows) {
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: VxTokens.keyGap),
          Expanded(
            child: Row(
              children: [
                for (var c = 0; c < rows[r].length; c++) ...[
                  if (c > 0) const SizedBox(width: VxTokens.keyGap),
                  Expanded(child: _mainKey(rows[r][c], ref)),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _mainKey(KeySpec spec, WidgetRef ref) {
    return VxKey(
      key: ValueKey('key:${spec.id}'),
      spec: spec,
      textStyle: _styleFor(spec.id),
      mathFontSize: 22,
      onAction: (action) => _fire(ref, action),
      // `✓` (numeric): special key without an action.
      onTap: onConfirm,
    );
  }

  void _fire(WidgetRef ref, KeyAction action) =>
      dispatchKeyAction(ref, action, target: target);

  static final RegExp _digitId = RegExp(r'^d\d$');

  /// Text style per key: tabular digits, light operators.
  TextStyle _styleFor(String id) {
    if (id == 'clear' || id == 'ans') return VxType.keyTool;
    // `d0`…`d9` only: `div` is an operator.
    if (_digitId.hasMatch(id) || id == 'separator') return VxType.keyDigit;
    return VxType.keyOperator;
  }
}
