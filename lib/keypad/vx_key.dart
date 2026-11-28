import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/colors.dart';
import '../design/haptics.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../l10n/src/app_localizations.dart';
import '../math_render/math_view.dart';
import '../state/key_action.dart';
import 'dispatch.dart';
import 'layout_spec.dart';
import 'shift.dart';
import 'speech.dart';

/// When a key fires (concept 6.4).
enum KeyTrigger {
  /// Main field/toolbar: fires on pointer down.
  ///
  /// Every key processes its own pointer; several fingers at once are
  /// allowed.
  down,

  /// Deck: fires on tap up.
  ///
  /// Canceled if the finger moves more than [VxKey.tapSlop] (the deck can
  /// be swiped horizontally).
  tapUp,
}

/// A key of the Vertex keypad.
///
/// [KeyTrigger.down] fires on pointer down and, with [KeySpec.repeat],
/// repeats after 400 ms at 12/s, after 1.5 s at 24/s (concept 6.4).
/// [KeyTrigger.tapUp] fires on release, provided the finger moved at
/// most [tapSlop].
///
/// SHIFT (concept 6.3): if [shiftProvider] is armed, the key triggers
/// its second function ([KeySpec.shifted]), otherwise its main
/// function; in both cases SHIFT is released afterwards. Holding a
/// tap-up key with a second function ([longPressDelay]) triggers the
/// second function directly.
final class VxKey extends ConsumerStatefulWidget {
  const VxKey({
    super.key,
    required this.spec,
    this.trigger = KeyTrigger.down,
    this.textStyle,
    this.mathFontSize,
    this.onAction,
    this.onTap,
    this.onSpecial,
    this.semanticSelected,
    this.semanticLabel,
    this.keepsShift = false,
    this.hitPadding = EdgeInsets.zero,
    this.outline,
  });

  /// Key spec (label, action, kind).
  final KeySpec spec;

  /// When the key fires.
  final KeyTrigger trigger;

  /// Text style (default: [VxType.keyDigit]).
  final TextStyle? textStyle;

  /// Math label size (default 22).
  final double? mathFontSize;

  /// Action sink (default: the active editor).
  final void Function(KeyAction action)? onAction;

  /// Special keys without a [KeyAction] (tabs, pickers, confirm).
  final VoidCallback? onTap;

  /// Special keys without a [KeyAction] but with an ID (main or second
  /// function, e.g. `sto`/`rcl`); takes precedence over [onTap].
  final ValueChanged<String>? onSpecial;

  /// Reported as "selected" to screen readers without the selected look
  /// of [KeySpec.selected] (deck tabs: the underline shows it).
  final bool? semanticSelected;

  /// The key leaves an armed SHIFT alone (deck tabs: SHIFT, then a page
  /// change, then the second function, as with a swipe).
  final bool keepsShift;

  /// Spoken label instead of the one derived from [spec].
  final String? semanticLabel;

  /// Invisible margin around the key surface that still reacts to
  /// touch: small toolbar keys keep their look and get a 44 dp target.
  final EdgeInsets hitPadding;

  /// Outline of the key surface (SHIFT).
  final BoxBorder? outline;

  /// Hold duration after which the second function fires directly.
  static const Duration longPressDelay = Duration(milliseconds: 500);

  /// Cancel distance for [KeyTrigger.tapUp] (concept 6.4).
  static const double tapSlop = 12;

  /// Hold delay until repeating starts (concept 6.4).
  static const Duration repeatDelay = Duration(milliseconds: 400);

  /// Repeat speeds up after this hold duration (6.4).
  static const Duration repeatFastAfter = Duration(milliseconds: 1500);

  /// Slow repeat rate: 12/s (concept 6.4).
  static const Duration repeatSlow = Duration(microseconds: 83333);

  /// Fast repeat rate: 24/s (concept 6.4).
  static const Duration repeatFast = Duration(microseconds: 41667);

  @override
  ConsumerState<VxKey> createState() => _VxKeyState();
}

final class _VxKeyState extends ConsumerState<VxKey> {
  /// Active pointers (multi-touch: each pointer counts on its own).
  final Set<int> _pointers = {};

  /// Down position per pointer (tap-up slop).
  final Map<int, Offset> _downAt = {};

  /// Canceled tap-up pointers (slop exceeded).
  final Set<int> _cancelled = {};

  /// Repeat timer per pointer.
  final Map<int, _Repeat> _repeats = {};

  /// Hold timer per pointer (second function by long press).
  final Map<int, Timer> _holds = {};

  @override
  void dispose() {
    for (final r in _repeats.values) {
      r.cancel();
    }
    for (final t in _holds.values) {
      t.cancel();
    }
    super.dispose();
  }

  bool get _pressed => _pointers.isNotEmpty;

  /// Fires the key; SHIFT selects main or second function.
  void _fire() {
    final shift = ref.read(shiftProvider.notifier);
    if (widget.spec.id == shiftKeyId) {
      shift.toggle();
      VxHaptics.play(VxHaptic.light);
      return;
    }
    if (widget.keepsShift) {
      _run(widget.spec);
      return;
    }
    final armed = ref.read(shiftProvider);
    shift.disarm();
    _run(armed ? widget.spec.shifted ?? widget.spec : widget.spec);
  }

  /// Fires the second function directly (long press, semantics).
  void _fireShifted() {
    final shifted = widget.spec.shifted;
    if (shifted == null) return;
    ref.read(shiftProvider.notifier).disarm();
    _run(shifted);
  }

  void _run(KeySpec spec) {
    final action = spec.action;
    if (action != null) {
      if (widget.onAction != null) {
        widget.onAction!(action);
      } else {
        dispatchKeyAction(ref, action);
      }
    } else if (widget.onSpecial != null) {
      // Pickers and sheets: no editor action that would give feedback.
      VxHaptics.play(VxHaptic.light);
      widget.onSpecial!(spec.id);
    } else {
      widget.onTap?.call();
    }
  }

  void _onDown(PointerDownEvent e) {
    if (!widget.spec.enabled) return;
    _pointers.add(e.pointer);
    setState(() {});
    if (widget.trigger == KeyTrigger.tapUp) {
      _downAt[e.pointer] = e.position;
      if (widget.spec.shifted != null) {
        final pointer = e.pointer;
        _holds[pointer] = Timer(VxKey.longPressDelay, () {
          _holds.remove(pointer);
          if (!mounted || !_pointers.contains(pointer)) return;
          // Consumed: releasing no longer triggers the main function.
          _cancelled.add(pointer);
          _pointers.remove(pointer);
          setState(() {});
          _fireShifted();
        });
      }
      return;
    }
    _fire();
    if (widget.spec.repeat) _startRepeat(e.pointer);
  }

  void _onMove(PointerMoveEvent e) {
    if (widget.trigger != KeyTrigger.tapUp) return;
    final down = _downAt[e.pointer];
    if (down == null || _cancelled.contains(e.pointer)) return;
    if ((e.position - down).distance > VxKey.tapSlop) {
      _holds.remove(e.pointer)?.cancel();
      _cancelled.add(e.pointer);
      _pointers.remove(e.pointer);
      setState(() {});
    }
  }

  void _onUp(PointerUpEvent e) {
    _stopRepeat(e.pointer);
    _holds.remove(e.pointer)?.cancel();
    _downAt.remove(e.pointer);
    final wasActive = _pointers.remove(e.pointer);
    final cancelled = _cancelled.remove(e.pointer);
    if (wasActive) setState(() {});
    if (widget.trigger == KeyTrigger.tapUp &&
        wasActive &&
        !cancelled &&
        widget.spec.enabled) {
      _fire();
    }
  }

  void _onCancel(PointerCancelEvent e) {
    _stopRepeat(e.pointer);
    _holds.remove(e.pointer)?.cancel();
    _downAt.remove(e.pointer);
    _cancelled.remove(e.pointer);
    if (_pointers.remove(e.pointer)) setState(() {});
  }

  void _startRepeat(int pointer) {
    _stopRepeat(pointer);
    final repeat = _Repeat();
    _repeats[pointer] = repeat;
    repeat.delay = Timer(VxKey.repeatDelay, () {
      if (!repeat.cancelled) {
        _fire();
        repeat.periodic = Timer.periodic(VxKey.repeatSlow, (_) {
          if (!repeat.cancelled) _fire();
        });
      }
    });
    repeat.accelerate = Timer(VxKey.repeatFastAfter, () {
      if (repeat.cancelled) return;
      repeat.periodic?.cancel();
      repeat.periodic = Timer.periodic(VxKey.repeatFast, (_) {
        if (!repeat.cancelled) _fire();
      });
    });
  }

  void _stopRepeat(int pointer) {
    _repeats.remove(pointer)?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    final spec = widget.spec;
    final isShift = spec.id == shiftKeyId;
    final shifted = spec.shifted;
    // Only SHIFT itself and keys with a second function react to SHIFT.
    final armed = (isShift || shifted != null) && ref.watch(shiftProvider);
    final shiftedActive = shifted != null && armed && spec.enabled;
    // Only the SHIFT key itself is filled while it is armed: it says
    // that SHIFT is on. The other keys keep their surface and swap the
    // sizes of their two labels.
    final shiftHighlighted = isShift && armed;
    final pressed = _pressed && spec.enabled;
    final highlighted = shiftHighlighted || spec.selected;
    final bg = shiftHighlighted
        ? colors.keyShift
        : spec.selected && !pressed
        ? colors.signal
        : _background(colors, spec.kind, pressed);
    final fg = highlighted
        ? colors.bg
        : _foreground(colors, spec.kind, spec.enabled);
    final base = widget.textStyle ?? VxType.keyDigit;
    // An explicit style color wins (e.g. defined names in the picker);
    // disabled is always tertiary. With SHIFT armed, the main function
    // steps back through its smaller font.
    final mainColor = spec.enabled && !highlighted ? base.color ?? fg : fg;
    final style = base.copyWith(
      color: mainColor,
      fontSize: shiftedActive
          ? (base.fontSize ?? 17) * _secondaryScale
          : base.fontSize,
    );
    final mainLabel = _KeyLabelView(
      label: spec.label,
      style: style,
      mathFontSize:
          (widget.mathFontSize ?? 22) * (shiftedActive ? _secondaryScale : 1),
      placeholderColor: highlighted ? fg : colors.keyPlaceholder,
      mathColor: mainColor,
    );
    return Semantics(
      button: true,
      enabled: spec.enabled,
      toggled: isShift ? armed : null,
      selected: spec.selected ? true : widget.semanticSelected,
      // Exclude child semantics: otherwise the visible text ("sin")
      // would be read in addition to the spoken label ("sine").
      excludeSemantics: true,
      label: widget.semanticLabel ?? _spokenLabel(context, spec, shiftedActive),
      onTap: spec.enabled ? _fire : null,
      onLongPress: shifted != null && spec.enabled ? _fireShifted : null,
      child: Listener(
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: _onUp,
        onPointerCancel: _onCancel,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          margin: widget.hitPadding,
          decoration: BoxDecoration(
            color: bg,
            border: widget.outline,
            borderRadius: BorderRadius.circular(
              spec.kind == KeyKind.ghost || spec.kind == KeyKind.deck
                  ? VxTokens.radiusDeckKey
                  : VxTokens.radiusKey,
            ),
          ),
          alignment: Alignment.center,
          child: shifted == null
              ? mainLabel
              : _ShiftedLabels(
                  active: shiftedActive,
                  main: mainLabel,
                  secondary: _KeyLabelView(
                    label: shifted.label,
                    // Golden and of one weight, armed or not: text and
                    // painted math labels then look alike.
                    style: base.copyWith(
                      color: colors.keyShift,
                      fontSize:
                          (base.fontSize ?? 17) *
                          (shiftedActive ? 1 : _secondaryScale),
                      fontWeight: FontWeight.w500,
                    ),
                    mathFontSize:
                        (widget.mathFontSize ?? 22) *
                        (shiftedActive ? 1 : _secondaryScale),
                    placeholderColor: colors.keyShift,
                    mathColor: colors.keyShift,
                  ),
                ),
        ),
      ),
    );
  }

  Color _background(VxColors colors, KeyKind kind, bool pressed) {
    if (pressed) {
      return kind == KeyKind.commit
          ? colors.commit.withValues(alpha: 0.75)
          : colors.keyPressed;
    }
    return switch (kind) {
      KeyKind.digit => colors.keyDigit,
      KeyKind.op => colors.keyOp,
      KeyKind.commit => colors.commit,
      KeyKind.deck => colors.deckKey,
      KeyKind.ghost => Colors.transparent,
    };
  }

  Color _foreground(VxColors colors, KeyKind kind, bool enabled) {
    if (!enabled) return colors.text3;
    return kind == KeyKind.commit ? colors.onCommit : colors.text1;
  }

  /// Size of the second function relative to the main label.
  static const double _secondaryScale = 0.65;

  /// Spoken name (concept 10.13, see [keySpeechLabel]); with a second
  /// function "sine, shift: arcsine".
  ///
  /// With SHIFT armed the key is what it does next: only the second
  /// function is spoken.
  String _spokenLabel(BuildContext context, KeySpec spec, bool shiftedActive) {
    final l10n = AppLocalizations.of(context);
    final main = keySpeechLabel(l10n, spec);
    final shifted = spec.shifted;
    if (shifted == null) return main;
    if (shiftedActive) return keySpeechLabel(l10n, shifted);
    return l10n.speechWithShift(main, keySpeechLabel(l10n, shifted));
  }
}

/// Repeat timer of a pointer.
final class _Repeat {
  Timer? delay;
  Timer? periodic;
  Timer? accelerate;
  bool cancelled = false;

  void cancel() {
    cancelled = true;
    delay?.cancel();
    periodic?.cancel();
    accelerate?.cancel();
  }
}

/// Label view: text and math centered and fitted.
///
/// Text never wraps (one line); if it does not fit into the key it is
/// shrunk instead of wrapped (e.g. `CONST` on narrow devices).
final class _KeyLabelView extends StatelessWidget {
  const _KeyLabelView({
    required this.label,
    required this.style,
    required this.mathFontSize,
    required this.placeholderColor,
    this.mathColor,
  });

  final KeyLabel label;
  final TextStyle style;
  final double mathFontSize;

  /// Outline color of empty slots in template labels (`□`).
  final Color placeholderColor;

  /// Text color of math labels (default: theme primary text).
  final Color? mathColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: VxTokens.space4),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: switch (label) {
        TextLabel(:final text, :final italic) => Text(
          text,
          maxLines: 1,
          softWrap: false,
          style: italic ? style.copyWith(fontStyle: FontStyle.italic) : style,
        ),
        MathLabel(:final row) => MathView(
          row: row,
          fontSize: mathFontSize,
          textColor: mathColor,
          // Function names and parentheses like the rest of the text: in the
          // secondary color `f(x)` and `logₙ(x)` looked disabled, and
          // second functions would not be golden.
          secondaryColor: mathColor ?? VxColors.of(context).text1,
          tertiaryColor: placeholderColor,
          // The key itself carries the spoken label.
          semantics: false,
        ),
      },
    ),
  );
}

/// Second function at the top, main label below. With SHIFT active the
/// second function becomes large and the main label small. Positions
/// and key dimensions stay the same, also for flat landscape keys.
final class _ShiftedLabels extends StatelessWidget {
  const _ShiftedLabels({
    required this.main,
    required this.secondary,
    required this.active,
  });

  final Widget main;
  final Widget secondary;
  final bool active;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final h = constraints.maxHeight;
      // The active function gets the larger share of the key.
      final top = h * (active ? 0.60 : 0.36);
      // Tall templates like the mixed fraction fill their area completely.
      // The gaps keep them away from the key edge and from the other label.
      return Column(
        children: [
          SizedBox(
            height: top,
            child: Padding(
              padding: EdgeInsets.only(top: h * 0.05),
              child: Center(child: secondary),
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: h * 0.03),
              child: Center(child: main),
            ),
          ),
          SizedBox(height: h * 0.08),
        ],
      );
    },
  );
}
