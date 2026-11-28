import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/colors.dart';
import '../design/haptics.dart';
import '../design/typography.dart';
import '../l10n/src/app_localizations.dart';
import '../state/key_action.dart';
import 'dispatch.dart';
import 'layout_spec.dart';
import 'letter_picker_state.dart';
import 'shift.dart';
import 'vx_key.dart';

/// Keypad toolbar (concept 6.1): SHIFT, cursor, deck tabs, undo/redo.
///
/// Height 44 dp (set by the caller). `SHIFT` sits here instead of in
/// the deck so it stays visible on every page. Without tabs ([showTabs]
/// = false, numeric variant) there is no deck and therefore no `SHIFT`;
/// cursor and undo move apart.
final class KeyToolbar extends ConsumerWidget {
  const KeyToolbar({
    super.key,
    required this.page,
    required this.onPage,
    this.showTabs = true,
    this.tabs = DeckPage.values,
    this.editing = true,
  });

  /// Active deck page (underline).
  final DeckPage page;

  /// Tab change.
  final ValueChanged<DeckPage> onPage;

  /// Show tabs (the numeric variant hides them).
  final bool showTabs;

  /// Visible tabs (landscape: only Number systems/More, Std is fixed at
  /// the top).
  final List<DeckPage> tabs;

  /// Cursor keys and undo are usable (`false` for number fields, which
  /// have neither a cursor nor an undo stack).
  final bool editing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void fire(KeyAction action) => dispatchKeyAction(ref, action);
    void undo(KeyAction action) {
      ref.read(shiftProvider.notifier).disarm();
      fire(action);
    }

    // An open letter picker covers the deck: the tabs give way to its
    // title, which says whether a tap stores or recalls.
    final picker = ref.watch(letterPickerProvider);
    final l10n = AppLocalizations.of(context);
    final title = picker == null || !showTabs
        ? null
        : Semantics(
            header: true,
            child: Text(
              picker == LetterPickerMode.store
                  ? l10n.pickerStoreTitle
                  : l10n.pickerRecallTitle,
              key: const ValueKey('picker:title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: VxType.label.copyWith(color: VxColors.of(context).text1),
            ),
          );
    return LayoutBuilder(
      builder: (context, constraints) =>
          _row(fire, undo, _tabLayout(context, constraints.maxWidth), title),
    );
  }

  /// Tab widths by label length and one shared label style.
  ///
  /// "Number systems" needs more room than "More": equally wide tabs
  /// would have shrunk the long label. If the space is not enough overall
  /// (large text, narrow device), all labels shrink equally.
  ({TextStyle style, List<int> flex}) _tabLayout(
    BuildContext context,
    double width,
  ) {
    const base = VxType.label;
    final even = [for (final _ in tabs) 1];
    if (!showTabs || tabs.isEmpty || !width.isFinite) {
      return (style: base, flex: even);
    }
    final l10n = AppLocalizations.of(context);
    final widths = [
      for (final page in tabs) _labelWidth(context, _tabLabel(l10n, page)),
    ];
    // Per tab: VxKey inset (2 × 4 dp) and some air to the neighbor.
    const padding = 8 + 2 * 2;
    final available =
        width - _ShiftKey.width - 3 * _ToolbarKey.width - tabs.length * padding;
    final needed = widths.fold(0.0, (a, b) => a + b);
    if (available <= 0 || needed <= 0) return (style: base, flex: even);
    final scale = needed > available ? available / needed : 1.0;
    return (
      style: scale < 1 ? base.copyWith(fontSize: base.fontSize! * scale) : base,
      // No tab narrower than the minimum tap target where space allows.
      flex: [
        for (final w in widths)
          math.max(w * scale + padding, _ToolbarKey.width).round(),
      ],
    );
  }

  static double _labelWidth(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: VxType.label),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _row(
    void Function(KeyAction action) fire,
    void Function(KeyAction action) undo,
    ({TextStyle style, List<int> flex}) layout,
    Widget? title,
  ) {
    return Row(
      children: [
        if (showTabs) const _ShiftKey(),
        _ToolbarKey(
          spec: KeySpec(
            id: 'left',
            label: const KeyLabel.text('◀'),
            action: const MoveLeftAction(),
            kind: KeyKind.ghost,
            repeat: true,
            enabled: editing,
          ),
          onAction: fire,
        ),
        _ToolbarKey(
          spec: KeySpec(
            id: 'right',
            label: const KeyLabel.text('▶'),
            action: const MoveRightAction(),
            kind: KeyKind.ghost,
            repeat: true,
            enabled: editing,
          ),
          onAction: fire,
        ),
        if (title != null)
          Expanded(child: title)
        else if (showTabs)
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              flex: layout.flex[i],
              child: _Tab(
                page: tabs[i],
                active: tabs[i] == page,
                style: layout.style,
                onTap: () {
                  VxHaptics.play(VxHaptic.light);
                  onPage(tabs[i]);
                },
              ),
            )
        else
          const Spacer(),
        _UndoKey(
          // Like every other key, undo/redo releases an armed SHIFT.
          onAction: undo,
          enabled: editing,
        ),
      ],
    );
  }
}

/// `SHIFT` (concept 6.3): outlined in gold like the second functions,
/// armed in the signal color. The next key with a second function
/// triggers it.
final class _ShiftKey extends ConsumerWidget {
  const _ShiftKey();

  /// Width in the toolbar.
  static const double width = 52;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = VxColors.of(context);
    final armed = ref.watch(shiftProvider);
    return SizedBox(
      width: width,
      // The outlined surface is 30 dp high; the whole toolbar cell reacts.
      child: VxKey(
        key: const ValueKey('key:$shiftKeyId'),
        spec: const KeySpec(
          id: shiftKeyId,
          label: KeyLabel.text('SHIFT'),
          kind: KeyKind.ghost,
        ),
        hitPadding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        outline: armed ? null : Border.all(color: colors.keyShift, width: 1.5),
        // Armed: text in the background color on the signal surface (VxKey).
        textStyle: VxType.keyTool.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: armed ? null : colors.keyShift,
        ),
      ),
    );
  }
}

/// Tab label of a deck page.
String _tabLabel(AppLocalizations l10n, DeckPage page) => switch (page) {
  DeckPage.std => l10n.keypadTabStd,
  DeckPage.sys => l10n.keypadTabSys,
  DeckPage.more => l10n.keypadTabMore,
};

/// Toolbar key of fixed width.
final class _ToolbarKey extends StatelessWidget {
  const _ToolbarKey({required this.spec, required this.onAction});

  final KeySpec spec;
  final void Function(KeyAction action) onAction;

  /// Width (also for the undo key): the minimum tap target, narrower
  /// than a main key so that all tabs fit next to `SHIFT`.
  static const double width = 44;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: double.infinity,
    child: VxKey(
      key: ValueKey('key:${spec.id}'),
      spec: spec,
      textStyle: VxType.keyTool,
      onAction: onAction,
    ),
  );
}

/// Deck tab with a 2 dp underline (concept 6.3).
final class _Tab extends StatelessWidget {
  const _Tab({
    required this.page,
    required this.active,
    required this.style,
    required this.onTap,
  });

  final DeckPage page;
  final bool active;

  /// Shared label style of all tabs.
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final label = _tabLabel(AppLocalizations.of(context), page);
    // The key fills the whole toolbar height (tap target); the
    // underline lies on top of its lower edge.
    return Stack(
      children: [
        Positioned.fill(
          child: VxKey(
            key: ValueKey('tab:${page.name}'),
            spec: KeySpec(
              id: 'tab:${page.name}',
              label: KeyLabel.text(label),
              kind: KeyKind.ghost,
            ),
            textStyle: style,
            semanticSelected: active,
            keepsShift: true,
            onTap: onTap,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: active ? colors.text1 : Colors.transparent,
            ),
          ),
        ),
      ],
    );
  }
}

/// Undo key: tap = undo, hold (500 ms) = redo (concept 6.1).
final class _UndoKey extends StatefulWidget {
  const _UndoKey({required this.onAction, this.enabled = true});

  final void Function(KeyAction action) onAction;

  /// `false`: shown in the tertiary color, no reaction.
  final bool enabled;

  @override
  State<_UndoKey> createState() => _UndoKeyState();
}

final class _UndoKeyState extends State<_UndoKey> {
  Timer? _hold;
  bool _consumed = false;
  bool _pressed = false;

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  void _onDown(PointerDownEvent _) {
    if (!widget.enabled) return;
    _consumed = false;
    setState(() => _pressed = true);
    _hold = Timer(const Duration(milliseconds: 500), () {
      _consumed = true;
      VxHaptics.play(VxHaptic.medium);
      widget.onAction(const RedoAction());
    });
  }

  void _onUp(PointerUpEvent _) {
    if (!_pressed) return;
    _hold?.cancel();
    setState(() => _pressed = false);
    if (!_consumed) widget.onAction(const UndoAction());
  }

  void _onCancel(PointerCancelEvent _) {
    _hold?.cancel();
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final l10n = AppLocalizations.of(context);
    return Semantics(
      button: true,
      enabled: widget.enabled,
      // The glyph `↶` is not read; redo is the long-press action.
      excludeSemantics: true,
      label: l10n.speechUndo,
      onTap: widget.enabled ? () => widget.onAction(const UndoAction()) : null,
      onLongPress: widget.enabled
          ? () => widget.onAction(const RedoAction())
          : null,
      onLongPressHint: l10n.speechRedoHint,
      child: Listener(
        onPointerDown: _onDown,
        onPointerUp: _onUp,
        onPointerCancel: _onCancel,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          width: _ToolbarKey.width,
          height: double.infinity,
          decoration: BoxDecoration(
            color: _pressed ? colors.surface3 : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            '↶',
            style: VxType.keyTool.copyWith(
              color: widget.enabled ? colors.text1 : colors.text3,
            ),
          ),
        ),
      ),
    );
  }
}
