import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

import 'math_style.dart';

// Box tree -------------------------------------------------------------------

/// A laid-out box with width and ascent/descent relative to the baseline.
///
/// Every box knows the editor path of its row (concept 7.7).
sealed class LayoutBox {
  const LayoutBox({required this.path});

  /// Path of the row that produced this box.
  final EditorPath path;

  double get width;
  double get ascent;
  double get descent;
  double get height => ascent + descent;
}

/// Measured text run (a character, a function name, a chip text).
final class TextBox extends LayoutBox {
  const TextBox({
    required super.path,
    required this.text,
    required this.fontSize,
    required this.italic,
    required this.tabular,
    required this.color,
    required this.width,
    required this.ascent,
    required this.descent,
  });

  final String text;
  final double fontSize;
  final bool italic;
  final bool tabular;
  final Color color;

  @override
  final double width;
  @override
  final double ascent;
  @override
  final double descent;
}

/// Horizontal rule (fraction bar), centered on its baseline.
final class HRuleBox extends LayoutBox {
  const HRuleBox({
    required super.path,
    required this.width,
    required this.thickness,
    required this.color,
  });

  @override
  final double width;
  final double thickness;
  final Color color;

  @override
  double get ascent => thickness / 2;
  @override
  double get descent => thickness / 2;
}

/// Vertical rule (painted absolute value bar), flush at the top.
final class VRuleBox extends LayoutBox {
  const VRuleBox({
    required super.path,
    required this.height,
    required this.thickness,
    required this.color,
  });

  @override
  final double height;
  final double thickness;
  final Color color;

  @override
  double get width => thickness;
  @override
  double get ascent => height;
  @override
  double get descent => 0;
}

/// Painted root sign (hook + vinculum), origin at the top left.
final class RootSignBox extends LayoutBox {
  const RootSignBox({
    required super.path,
    required this.width,
    required this.height,
    required this.thickness,
    required this.hookWidth,
    required this.color,
  });

  @override
  final double width;
  @override
  final double height;
  final double thickness;
  final double hookWidth;
  final Color color;

  @override
  double get ascent => height;
  @override
  double get descent => 0;
}

/// Painted scaling parenthesis, origin at the top left.
final class StretchParenBox extends LayoutBox {
  const StretchParenBox({
    required super.path,
    required this.left,
    required this.width,
    required this.height,
    required this.thickness,
    required this.color,
  });

  final bool left;
  @override
  final double width;
  @override
  final double height;
  final double thickness;
  final Color color;

  @override
  double get ascent => height;
  @override
  double get descent => 0;
}

/// Placeholder of an empty slot, centered on the math axis.
final class PlaceholderBox extends LayoutBox {
  const PlaceholderBox({
    required super.path,
    required this.slot,
    required this.active,
    required this.width,
    required this.height,
    required this.border,
  });

  /// Path of the empty slot.
  final EditorPath slot;
  final bool active;
  @override
  final double width;
  @override
  final double height;
  final Color border;

  @override
  double get ascent => height / 2 + _axisFor(height);
  @override
  double get descent => height / 2 - _axisFor(height);

  /// Axis position computed back from the height (height = 0.75 em).
  static double _axisFor(double height) =>
      MathMetrics.mathAxis * height / MathMetrics.placeholderHeight;
}

/// Background of the ValueChip capsule, origin at the top left.
final class ChipBgBox extends LayoutBox {
  const ChipBgBox({
    required super.path,
    required this.width,
    required this.height,
    required this.radius,
    required this.background,
  });

  @override
  final double width;
  @override
  final double height;
  final double radius;
  final Color background;

  @override
  double get ascent => height;
  @override
  double get descent => 0;
}

/// Child of a row with an X offset (Y follows from the baseline).
typedef RowChild = ({LayoutBox box, double dx});

/// Laid-out row with baseline alignment and cursor X positions.
final class RowBox extends LayoutBox {
  const RowBox({
    required super.path,
    required this.children,
    required this.width,
    required this.ascent,
    required this.descent,
    required this.cursorX,
  });

  final List<RowChild> children;
  @override
  final double width;
  @override
  final double ascent;
  @override
  final double descent;

  /// X position of the cursor before node `i` (`cursorX[n]` = end of row).
  final List<double> cursorX;
}

/// Child with a free offset relative to the top left corner.
typedef FreeChild = ({LayoutBox box, double dx, double dy});

/// Freely positioned children (fractions, roots, functions, chips, …).
final class FreeBox extends LayoutBox {
  const FreeBox({
    required super.path,
    required this.children,
    required this.width,
    required this.ascent,
    required this.descent,
  });

  final List<FreeChild> children;
  @override
  final double width;
  @override
  final double ascent;
  @override
  final double descent;
}

// Result ---------------------------------------------------------------------

/// A cursor position with its caret rectangle (absolute in the layout).
@immutable
final class CaretAnchor {
  const CaretAnchor({required this.cursor, required this.rect});

  final Cursor cursor;
  final Rect rect;
}

/// Laid-out root row with all caret anchors.
final class RowLayout {
  const RowLayout({required this.box, required this.anchors});

  final RowBox box;
  final List<CaretAnchor> anchors;
}

// Text measurement -----------------------------------------------------------

/// LRU cache for measured [TextPainter]s (concept 16.4, rule 8).
///
/// The key is (text, size, style, color); hits share the painter.
final class TextMeasureCache {
  TextMeasureCache({this.maxSize = 512}) : assert(maxSize > 0);

  final int maxSize;
  final LinkedHashMap<String, TextPainter> _painters = LinkedHashMap();

  /// Measured painter for [text] in the given style.
  TextPainter painter(
    String text, {
    required double fontSize,
    required bool italic,
    required bool tabular,
    required Color color,
    FontWeight weight = FontWeight.w400,
  }) {
    final key =
        '$text\x00$fontSize\x00$italic\x00$tabular\x00${color.toARGB32()}\x00$weight';
    final hit = _painters.remove(key);
    if (hit != null) {
      _painters[key] = hit;
      return hit;
    }
    final features = <FontFeature>[
      if (tabular) const FontFeature.tabularFigures(),
      if (italic) FontFeature.characterVariant(5),
    ];
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: fontSize,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          fontWeight: weight,
          color: color,
          fontFeatures: features,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _painters[key] = painter;
    while (_painters.length > maxSize) {
      _painters.remove(_painters.keys.first)?.dispose();
    }
    return painter;
  }

  /// Releases all painters (native paragraphs); the cache stays usable.
  void dispose() {
    for (final painter in _painters.values) {
      painter.dispose();
    }
    _painters.clear();
  }

  /// Number of cached painters (for tests only).
  int get length => _painters.length;
}

/// Lays out [row] with [style] as a box tree.
///
/// Empty slots become placeholders; [activeSlot] gets the signal
/// frame. All cursor positions end up in [RowLayout.anchors] with
/// absolute caret rectangles.
RowLayout layout(
  MathRow row,
  MathStyle style, {
  TextMeasureCache? cache,
  EditorPath? activeSlot,
}) {
  final ctx = _Ctx(
    style: style,
    cache: cache ?? TextMeasureCache(),
    activeSlot: activeSlot,
  );
  final box = _layoutRow(row, EditorPath([]), 1, ctx, 0);
  return RowLayout(box: box, anchors: ctx.anchors);
}

final class _Ctx {
  _Ctx({required this.style, required this.cache, this.activeSlot});

  final MathStyle style;
  final TextMeasureCache cache;
  final EditorPath? activeSlot;
  final List<CaretAnchor> anchors = [];

  /// Fallback key for empty rows: metrics of `(` (full line height).
  TextBox strut(EditorPath path, double scale) =>
      _text('(', path, style.em * scale, this);
}

// Anchors --------------------------------------------------------------------

/// Shifts the anchors `[from, to)` by ([dx], [dy]).
void _shiftRange(_Ctx ctx, int from, int to, double dx, double dy) {
  if (dx == 0 && dy == 0) return;
  for (var k = from; k < to; k++) {
    final a = ctx.anchors[k];
    ctx.anchors[k] = CaretAnchor(
      cursor: a.cursor,
      rect: a.rect.shift(Offset(dx, dy)),
    );
  }
}

// Text -----------------------------------------------------------------------

TextBox _text(
  String text,
  EditorPath path,
  double size,
  _Ctx ctx, {
  bool italic = false,
  bool tabular = false,
  Color? color,
}) {
  final painter = ctx.cache.painter(
    text,
    fontSize: size,
    italic: italic,
    tabular: tabular,
    color: color ?? ctx.style.text,
  );
  final base = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  return TextBox(
    path: path,
    text: text,
    fontSize: size,
    italic: italic,
    tabular: tabular,
    color: color ?? ctx.style.text,
    width: painter.width,
    ascent: base,
    descent: painter.height - base,
  );
}

bool _isDigit(String c) =>
    c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

bool _isLetter(String c) =>
    c.length == 1 &&
    ((c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 122) ||
        (c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 90));

/// `true` for operator characters (pretty and ASCII, tolerant).
bool _isOpChar(String c) =>
    c == '+' ||
    c == '-' ||
    c == '−' ||
    c == '×' ||
    c == '*' ||
    c == '÷' ||
    c == '/';

/// `true` for `+`/`-` in unary position (start of row or after an operator).
bool _isUnarySign(MathRow row, int i) {
  final node = row.nodes[i];
  if (node is! CharNode) return false;
  final c = node.char;
  if (c != '+' && c != '-' && c != '−') return false;
  if (i == 0) return true;
  final prev = row.nodes[i - 1];
  return (prev is CharNode && _isOpChar(prev.char)) ||
      (prev is SymbolNode && prev.kind == SymbolKind.assign);
}

// Rows -----------------------------------------------------------------------

/// Space before node [i] (`i` > 0) within the row.
double _gap(MathNode left, MathRow row, int i, double em) {
  final right = row.nodes[i];
  if (right is SupNode || right is SciExpNode) return 0;
  if (right is SymbolNode &&
      (right.kind == SymbolKind.percent ||
          right.kind == SymbolKind.factorial ||
          right.kind == SymbolKind.degree)) {
    return 0;
  }
  if (_isUnarySign(row, i)) {
    // `+−x`: the space belongs to the binary operator; `−−x` stays tight.
    return _isUnarySign(row, i - 1) ? 0 : MathMetrics.opSpacing * em;
  }
  if (right is SymbolNode && right.kind == SymbolKind.assign) {
    return MathMetrics.opSpacing * em;
  }
  if (right is CharNode && _isOpChar(right.char)) {
    return MathMetrics.opSpacing * em;
  }
  if (left is SymbolNode && left.kind == SymbolKind.assign) {
    return MathMetrics.opSpacing * em;
  }
  if (left is CharNode && _isOpChar(left.char)) {
    return _isUnarySign(row, i - 1) ? 0 : MathMetrics.opSpacing * em;
  }
  if (left is ValueChipNode && right is CharNode && _isDigit(right.char)) {
    return MathMetrics.chipDigitGap * em;
  }
  return MathMetrics.implicitGap * em;
}

RowBox _layoutRow(
  MathRow row,
  EditorPath path,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final em = ctx.style.em * scale;
  if (row.nodes.isEmpty) {
    final s = ctx.strut(path, scale);
    ctx.anchors.add(
      CaretAnchor(
        cursor: Cursor(path, 0),
        rect: Rect.fromLTWH(
          -MathMetrics.caretWidth / 2,
          0,
          MathMetrics.caretWidth,
          s.height,
        ),
      ),
    );
    return RowBox(
      path: path,
      children: const [],
      width: 0,
      ascent: s.ascent,
      descent: s.descent,
      cursorX: const [0],
    );
  }
  final children = <RowChild>[];
  final boxes = <LayoutBox>[];
  final froms = <int>[];
  // cursorX[i] = left edge of child i; the gap belongs to the right boundary.
  final cursorX = <double>[];
  final literal = _literalRoles(row);
  var x = 0.0;
  var ascent = 0.0;
  var descent = 0.0;
  for (var i = 0; i < row.nodes.length; i++) {
    // No gaps inside a base literal (one number).
    final inLiteral = literal[i] != null && literal[i] != _LiteralRole.zero;
    if (i > 0 && !inLiteral) x += _gap(row.nodes[i - 1], row, i, em);
    cursorX.add(x);
    froms.add(ctx.anchors.length);
    final role = literal[i];
    final box = role == null
        ? _layoutNode(row.nodes[i], path, i, scale, ctx, fracDepth)
        : _literalChar((row.nodes[i] as CharNode).char, role, path, em, ctx);
    // X is known immediately, Y follows in phase 2 (baseline).
    _shiftRange(ctx, froms[i], ctx.anchors.length, x, 0);
    children.add((box: box, dx: x));
    boxes.add(box);
    x += box.width;
    if (box.ascent > ascent) ascent = box.ascent;
    if (box.descent > descent) descent = box.descent;
  }
  cursorX.add(x);
  froms.add(ctx.anchors.length);
  for (var i = 0; i < boxes.length; i++) {
    _shiftRange(ctx, froms[i], froms[i + 1], 0, ascent - boxes[i].ascent);
  }
  for (var i = 0; i <= row.nodes.length; i++) {
    ctx.anchors.add(
      CaretAnchor(
        cursor: Cursor(path, i),
        rect: Rect.fromLTWH(
          cursorX[i] - MathMetrics.caretWidth / 2,
          0,
          MathMetrics.caretWidth,
          ascent + descent,
        ),
      ),
    );
  }
  return RowBox(
    path: path,
    children: children,
    width: x,
    ascent: ascent,
    descent: descent,
    cursorX: cursorX,
  );
}

/// Role of a character in a base literal (`0xff`).
enum _LiteralRole { zero, prefix, digit }

/// Roles of all nodes of [row] (`null` = not a literal).
///
/// Only literals with a digit: a bare `0x` is (still) `0·x`.
List<_LiteralRole?> _literalRoles(MathRow row) {
  final roles = List<_LiteralRole?>.filled(row.length, null);
  for (final span in baseLiteralSpans(row)) {
    if (span.end == span.start + 2) continue;
    roles[span.start] = _LiteralRole.zero;
    roles[span.start + 1] = _LiteralRole.prefix;
    for (var k = span.start + 2; k < span.end; k++) {
      roles[k] = _LiteralRole.digit;
    }
  }
  return roles;
}

/// Character of a base literal: prefix `0x` muted, digits upright and
/// large (`0xFF`, not `0𝑥𝑓𝑓` like variables).
TextBox _literalChar(
  String char,
  _LiteralRole role,
  EditorPath path,
  double em,
  _Ctx ctx,
) => switch (role) {
  _LiteralRole.zero => _text(
    char,
    path,
    em,
    ctx,
    tabular: true,
    color: ctx.style.secondary,
  ),
  _LiteralRole.prefix => _text(
    char.toLowerCase(),
    path,
    em,
    ctx,
    color: ctx.style.secondary,
  ),
  _LiteralRole.digit => _text(char.toUpperCase(), path, em, ctx, tabular: true),
};

/// Slot [slotIndex] of node [nodeIndex]: row or placeholder.
LayoutBox _slot(
  MathRow content,
  EditorPath parent,
  int nodeIndex,
  int slotIndex,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final slot = parent.child(PathStep(nodeIndex, slotIndex));
  if (content.nodes.isEmpty) return _placeholder(slot, scale, ctx);
  return _layoutRow(content, slot, scale, ctx, fracDepth);
}

PlaceholderBox _placeholder(EditorPath slot, double scale, _Ctx ctx) {
  final em = ctx.style.em * scale;
  final w = MathMetrics.placeholderWidth * em;
  final h = MathMetrics.placeholderHeight * em;
  final active = ctx.activeSlot == slot;
  ctx.anchors.add(
    CaretAnchor(
      cursor: Cursor(slot, 0),
      rect: Rect.fromLTWH(
        (w - MathMetrics.caretWidth) / 2,
        0,
        MathMetrics.caretWidth,
        h,
      ),
    ),
  );
  return PlaceholderBox(
    path: slot,
    slot: slot,
    active: active,
    width: w,
    height: h,
    border: active ? ctx.style.signal : ctx.style.tertiary,
  );
}

// Nodes ----------------------------------------------------------------------

LayoutBox _layoutNode(
  MathNode node,
  EditorPath parent,
  int nodeIndex,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final em = ctx.style.em * scale;
  switch (node) {
    case CharNode(:final char):
      if (_isLetter(char)) {
        return _text(char, parent, em, ctx, italic: true);
      }
      return _text(char, parent, em, ctx, tabular: _isDigit(char));
    case SymbolNode(:final kind):
      return _layoutSymbol(kind, parent, em, ctx);
    case FractionNode(:final whole, :final numerator, :final denominator):
      return _layoutFraction(
        numerator,
        denominator,
        parent,
        nodeIndex,
        scale,
        ctx,
        fracDepth,
        whole: whole,
      );
    case SupNode(:final exponent):
      return _layoutSup(exponent, parent, nodeIndex, 0, scale, ctx, fracDepth);
    case RootNode(:final index, :final radicand):
      return _layoutRoot(
        index,
        radicand,
        parent,
        nodeIndex,
        scale,
        ctx,
        fracDepth,
      );
    case ParenNode(:final content):
      return _layoutDelimited(
        content,
        parent,
        nodeIndex,
        scale,
        ctx,
        fracDepth,
        abs: false,
      );
    case AbsNode(:final content):
      return _layoutDelimited(
        content,
        parent,
        nodeIndex,
        scale,
        ctx,
        fracDepth,
        abs: true,
      );
    case FuncNode(:final function, :final base, :final args):
      return _layoutFunc(
        function,
        base,
        args,
        parent,
        nodeIndex,
        scale,
        ctx,
        fracDepth,
      );
    case SciExpNode(:final exponent):
      return _layoutSciExp(
        exponent,
        parent,
        nodeIndex,
        0,
        scale,
        ctx,
        fracDepth,
      );
    case ValueChipNode(:final value):
      return _layoutChip(value, parent, scale, ctx, fracDepth);
  }
}

LayoutBox _layoutSymbol(
  SymbolKind kind,
  EditorPath parent,
  double em,
  _Ctx ctx,
) {
  switch (kind) {
    case SymbolKind.pi:
      return _text('π', parent, em, ctx);
    case SymbolKind.e:
      return _text('e', parent, em, ctx);
    case SymbolKind.ans:
      return _text('ans', parent, em, ctx);
    case SymbolKind.degree:
      return _text('°', parent, em, ctx);
    case SymbolKind.percent:
      return _text('%', parent, em, ctx);
    case SymbolKind.factorial:
      return _text('!', parent, em, ctx);
    case SymbolKind.assign:
      // Inter does not have U+2254: `:` and `=` composed tightly.
      final colon = _text(':', parent, em, ctx);
      final eq = _text('=', parent, em, ctx);
      final gap = MathMetrics.assignGap * em;
      final ascent = colon.ascent > eq.ascent ? colon.ascent : eq.ascent;
      final descent = colon.descent > eq.descent ? colon.descent : eq.descent;
      return FreeBox(
        path: parent,
        children: [
          (box: colon, dx: 0, dy: ascent - colon.ascent),
          (box: eq, dx: colon.width + gap, dy: ascent - eq.ascent),
        ],
        width: colon.width + gap + eq.width,
        ascent: ascent,
        descent: descent,
      );
  }
}

// Fraction -------------------------------------------------------------------

LayoutBox _layoutFraction(
  MathRow numerator,
  MathRow denominator,
  EditorPath parent,
  int nodeIndex,
  double scale,
  _Ctx ctx,
  int fracDepth, {
  MathRow? whole,
}) {
  final em = ctx.style.em * scale;
  final fromWhole = ctx.anchors.length;
  final integer = whole == null
      ? null
      : _slot(whole, parent, nodeIndex, 0, scale, ctx, fracDepth);
  final slotOffset = whole == null ? 0 : 1;
  final factor = fracDepth == 0 ? 1.0 : MathMetrics.fracNestedScale;
  var slotScale = scale * factor;
  if (slotScale < MathMetrics.fracMinScale) {
    slotScale = MathMetrics.fracMinScale;
  }
  if (slotScale > scale) slotScale = scale;
  final fromNum = ctx.anchors.length;
  final num = _slot(
    numerator,
    parent,
    nodeIndex,
    slotOffset,
    slotScale,
    ctx,
    fracDepth + 1,
  );
  final fromDen = ctx.anchors.length;
  final den = _slot(
    denominator,
    parent,
    nodeIndex,
    slotOffset + 1,
    slotScale,
    ctx,
    fracDepth + 1,
  );
  final endDen = ctx.anchors.length;
  final box = _assembleFraction(num, den, parent, em, ctx);
  final numChild = box.children[0];
  final denChild = box.children[2];
  _shiftRange(ctx, fromNum, fromDen, numChild.dx, numChild.dy);
  _shiftRange(ctx, fromDen, endDen, denChild.dx, denChild.dy);
  if (integer == null) return box;
  final gap = em * MathMetrics.mixedFractionGap;
  final ascent = (integer.ascent > box.ascent ? integer.ascent : box.ascent);
  final descent = (integer.descent > box.descent
      ? integer.descent
      : box.descent);
  _shiftRange(ctx, fromWhole, fromNum, 0, ascent - integer.ascent);
  _shiftRange(ctx, fromNum, endDen, integer.width + gap, ascent - box.ascent);
  return FreeBox(
    path: parent,
    width: integer.width + gap + box.width,
    ascent: ascent,
    descent: descent,
    children: [
      (box: integer, dx: 0, dy: ascent - integer.ascent),
      (box: box, dx: integer.width + gap, dy: ascent - box.ascent),
    ],
  );
}

/// Assembles numerator/denominator into a fraction (bar on the axis).
FreeBox _assembleFraction(
  LayoutBox num,
  LayoutBox den,
  EditorPath parent,
  double em,
  _Ctx ctx,
) {
  final thick = MathMetrics.ruleThickness * em;
  final overhang = MathMetrics.fracOverhang * em;
  final axis = MathMetrics.mathAxis * em;
  final numGap = MathMetrics.fracNumGap * em;
  final denGap = MathMetrics.fracDenGap * em;
  final contentW = num.width > den.width ? num.width : den.width;
  final width = contentW + 2 * overhang;
  final ascent = axis + thick / 2 + numGap + num.height;
  final descent = den.height + denGap + thick / 2 - axis;
  final barY = ascent - axis - thick / 2;
  final numX = (width - num.width) / 2;
  final denY = ascent - axis + thick / 2 + denGap;
  final denX = (width - den.width) / 2;
  return FreeBox(
    path: parent,
    children: [
      (box: num, dx: numX, dy: 0),
      (
        box: HRuleBox(
          path: parent,
          width: width,
          thickness: thick,
          color: ctx.style.text,
        ),
        dx: 0,
        dy: barY,
      ),
      (box: den, dx: denX, dy: denY),
    ],
    width: width,
    ascent: ascent,
    descent: descent,
  );
}

// Superscript ----------------------------------------------------------------

double _supScale(double scale) {
  var s = scale * MathMetrics.supScale;
  if (s < MathMetrics.supMinScale) s = MathMetrics.supMinScale;
  if (s > scale) s = scale;
  return s;
}

/// Scale of a small script (root index, log base): [factor] × [scale],
/// but like exponents never below [MathMetrics.supMinScale] of the root
/// size (and never larger than the surrounding row).
double _scriptScale(double scale, double factor) {
  var s = scale * factor;
  if (s < MathMetrics.supMinScale) s = MathMetrics.supMinScale;
  if (s > scale) s = scale;
  return s;
}

/// Raises [content] to exponent level (baseline raised by 0.45 em).
FreeBox _raised(EditorPath parent, LayoutBox content, double raise) {
  final ascent = raise + content.ascent;
  final descent = content.descent > raise ? content.descent - raise : 0.0;
  return FreeBox(
    path: parent,
    children: [(box: content, dx: 0, dy: 0)],
    width: content.width,
    ascent: ascent,
    descent: descent,
  );
}

LayoutBox _layoutSup(
  MathRow exponent,
  EditorPath parent,
  int nodeIndex,
  int slotIndex,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final raise = MathMetrics.supRaise * ctx.style.em * scale;
  // The exponent sits at the origin of the raised box: no anchor shift.
  final exp = _slot(
    exponent,
    parent,
    nodeIndex,
    slotIndex,
    _supScale(scale),
    ctx,
    fracDepth,
  );
  return _raised(parent, exp, raise);
}

LayoutBox _layoutSciExp(
  MathRow exponent,
  EditorPath parent,
  int nodeIndex,
  int slotIndex,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final em = ctx.style.em * scale;
  final times = _text('×', parent, em, ctx);
  final ten = _text('10', parent, em, ctx, tabular: true);
  final raise = MathMetrics.supRaise * em;
  final fromExp = ctx.anchors.length;
  final exp = _slot(
    exponent,
    parent,
    nodeIndex,
    slotIndex,
    _supScale(scale),
    ctx,
    fracDepth,
  );
  final endExp = ctx.anchors.length;
  final ascent = [
    times.ascent,
    ten.ascent,
    raise + exp.ascent,
  ].reduce((a, b) => a > b ? a : b);
  final descent = [times.descent, ten.descent].reduce((a, b) => a > b ? a : b);
  final expDescent = exp.descent > raise ? exp.descent - raise : 0.0;
  final expX = times.width + ten.width;
  final expY = ascent - raise - exp.ascent;
  _shiftRange(ctx, fromExp, endExp, expX, expY);
  return FreeBox(
    path: parent,
    children: [
      (box: times, dx: 0, dy: ascent - times.ascent),
      (box: ten, dx: times.width, dy: ascent - ten.ascent),
      (box: exp, dx: expX, dy: expY),
    ],
    width: expX + exp.width,
    ascent: ascent,
    descent: descent > expDescent ? descent : expDescent,
  );
}

// Root -----------------------------------------------------------------------

LayoutBox _layoutRoot(
  MathRow? index,
  MathRow radicand,
  EditorPath parent,
  int nodeIndex,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final em = ctx.style.em * scale;
  final thick = MathMetrics.ruleThickness * em;
  final gap = MathMetrics.rootGap * em;
  final overhang = MathMetrics.rootOverhang * em;
  final hookW = MathMetrics.rootHookWidth * em;
  // Slot order as in `Slots`: index, radicand.
  final hasIndex = index != null;
  final fromRad = ctx.anchors.length;
  final rad = _slot(
    radicand,
    parent,
    nodeIndex,
    hasIndex ? 1 : 0,
    scale,
    ctx,
    fracDepth,
  );
  final endRad = ctx.anchors.length;
  LayoutBox? idx;
  int fromIdx = endRad;
  int endIdx = endRad;
  if (index != null) {
    fromIdx = ctx.anchors.length;
    idx = _slot(
      index,
      parent,
      nodeIndex,
      0,
      _scriptScale(scale, MathMetrics.rootIndexScale),
      ctx,
      fracDepth,
    );
    endIdx = ctx.anchors.length;
  }
  final idxW = idx?.width ?? 0;
  final signW = hookW + rad.width + overhang;
  final width = idxW + signW;
  final height = thick + gap + rad.height;
  // Radicand: to the left after the hook, at the top under the vinculum.
  final radX = idxW + hookW;
  final radY = thick + gap;
  _shiftRange(ctx, fromRad, endRad, radX, radY);
  var idxY = 0.0;
  if (idx != null) {
    // Foot of the index on the top edge of the vinculum (classic indent).
    idxY = thick - idx.height + 0.1 * em;
    if (idxY < 0) idxY = 0;
    _shiftRange(ctx, fromIdx, endIdx, 0, idxY);
  }
  final ascent = thick + gap + rad.ascent;
  return FreeBox(
    path: parent,
    children: [
      if (idx != null) (box: idx, dx: 0, dy: idxY),
      (
        box: RootSignBox(
          path: parent,
          width: signW,
          height: height,
          thickness: thick,
          hookWidth: hookW,
          color: ctx.style.text,
        ),
        dx: idxW,
        dy: 0,
      ),
      (box: rad, dx: radX, dy: radY),
    ],
    width: width,
    ascent: ascent,
    descent: rad.descent,
  );
}

// Parentheses ----------------------------------------------------------------

/// Encloses [content] in scaling parentheses or absolute value bars.
FreeBox _wrapDelimited({
  required LayoutBox content,
  required EditorPath parent,
  required double em,
  required _Ctx ctx,
  required bool ghost,
  required bool abs,
}) {
  final color = ctx.style.secondary;
  final closeColor = ghost ? ctx.style.tertiary : color;
  // Font glyphs as long as the content is no taller than a line of text.
  // Measured against the glyph itself: a fixed em factor depends on the
  // line height of the font (Inter: 1.21 em).
  final open = _text(abs ? '|' : '(', parent, em, ctx, color: color);
  if (content.height <= open.height + MathMetrics.glyphParenTolerance * em) {
    final close = _text(abs ? '|' : ')', parent, em, ctx, color: closeColor);
    final ascent = [
      open.ascent,
      content.ascent,
      close.ascent,
    ].reduce((a, b) => a > b ? a : b);
    final descent = [
      open.descent,
      content.descent,
      close.descent,
    ].reduce((a, b) => a > b ? a : b);
    return FreeBox(
      path: parent,
      children: [
        (box: open, dx: 0, dy: ascent - open.ascent),
        (box: content, dx: open.width, dy: ascent - content.ascent),
        (box: close, dx: open.width + content.width, dy: ascent - close.ascent),
      ],
      width: open.width + content.width + close.width,
      ascent: ascent,
      descent: descent,
    );
  }
  final clearance = MathMetrics.parenClearance * em;
  final thick = MathMetrics.parenThickness * em;
  final height = content.height + 2 * clearance;
  final sideW = abs ? thick : _stretchParenWidth(height, em);
  final ascent = content.ascent + clearance;
  final descent = content.descent + clearance;
  final dy = ascent - content.ascent - clearance;
  final LayoutBox openPainted = abs
      ? VRuleBox(path: parent, height: height, thickness: thick, color: color)
      : StretchParenBox(
          path: parent,
          left: true,
          width: sideW,
          height: height,
          thickness: thick,
          color: color,
        );
  final close = abs
      ? VRuleBox(
          path: parent,
          height: height,
          thickness: thick,
          color: closeColor,
        )
      : StretchParenBox(
          path: parent,
          left: false,
          width: sideW,
          height: height,
          thickness: thick,
          color: closeColor,
        );
  return FreeBox(
    path: parent,
    children: [
      (box: openPainted, dx: 0, dy: 0),
      (box: content, dx: sideW, dy: dy + clearance),
      (box: close, dx: sideW + content.width, dy: 0),
    ],
    width: 2 * sideW + content.width,
    ascent: ascent,
    descent: descent,
  );
}

/// Width of painted parentheses from the height (agent's choice, via golden).
double _stretchParenWidth(double height, double em) {
  final w = 0.2 * height + 0.1 * em;
  return w > 0.3 * em ? w : 0.3 * em;
}

/// Parenthesis or absolute value around one slot ([abs]).
LayoutBox _layoutDelimited(
  MathRow content,
  EditorPath parent,
  int nodeIndex,
  double scale,
  _Ctx ctx,
  int fracDepth, {
  required bool abs,
}) {
  final em = ctx.style.em * scale;
  final from = ctx.anchors.length;
  final inner = _slot(content, parent, nodeIndex, 0, scale, ctx, fracDepth);
  final end = ctx.anchors.length;
  // The width of the delimiters is only known now: move the anchors.
  final box = _wrapDelimited(
    content: inner,
    parent: parent,
    em: em,
    ctx: ctx,
    ghost: content.nodes.isEmpty,
    abs: abs,
  );
  final innerChild = box.children[1];
  _shiftRange(ctx, from, end, innerChild.dx, innerChild.dy);
  return box;
}

// Functions ------------------------------------------------------------------

String _funcDisplayName(FunctionRef function) => switch (function) {
  BuiltinRef(:final id) => Builtins.byId[id]?.displayName ?? id,
  UserFunctionRef(:final name) => name,
};

LayoutBox _layoutFunc(
  FunctionRef function,
  MathRow? base,
  List<MathRow> args,
  EditorPath parent,
  int nodeIndex,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final em = ctx.style.em * scale;
  final name = _text(
    _funcDisplayName(function),
    parent,
    MathMetrics.funcNameScale * em,
    ctx,
    color: ctx.style.functionName,
  );
  // Slot order as in `Slots`: base, arg1, arg2, …
  final hasBase = base != null;
  LayoutBox? baseBox;
  int fromBase = ctx.anchors.length;
  int endBase = fromBase;
  if (base != null) {
    fromBase = ctx.anchors.length;
    baseBox = _slot(
      base,
      parent,
      nodeIndex,
      0,
      _scriptScale(scale, MathMetrics.logBaseScale),
      ctx,
      fracDepth,
    );
    endBase = ctx.anchors.length;
  }
  final argBoxes = <LayoutBox>[];
  final argRanges = <(int, int)>[];
  for (var i = 0; i < args.length; i++) {
    final from = ctx.anchors.length;
    argBoxes.add(
      _slot(
        args[i],
        parent,
        nodeIndex,
        hasBase ? i + 1 : i,
        scale,
        ctx,
        fracDepth,
      ),
    );
    argRanges.add((from, ctx.anchors.length));
  }
  // Join arguments with `, `.
  final comma = _text(',', parent, em, ctx);
  final argGap = MathMetrics.funcArgGap * em;
  final kids = <FreeChild>[];
  var x = 0.0;
  var argAscent = 0.0;
  var argDescent = 0.0;
  for (var i = 0; i < argBoxes.length; i++) {
    if (i > 0) {
      kids.add((box: comma, dx: x, dy: 0)); // Y follows below
      x += comma.width + argGap;
    }
    kids.add((box: argBoxes[i], dx: x, dy: 0));
    x += argBoxes[i].width;
    if (argBoxes[i].ascent > argAscent) argAscent = argBoxes[i].ascent;
    if (argBoxes[i].descent > argDescent) argDescent = argBoxes[i].descent;
  }
  final argRow = FreeBox(
    path: parent,
    children: [
      for (final k in kids)
        (box: k.box, dx: k.dx, dy: argAscent - k.box.ascent),
    ],
    width: x,
    ascent: argAscent,
    descent: argDescent,
  );
  final wrapped = _wrapDelimited(
    content: argRow,
    parent: parent,
    em: em,
    ctx: ctx,
    ghost: false,
    abs: false,
  );
  // Move the anchors of the arguments to their final position.
  final wrappedInner = wrapped.children[1];
  for (var i = 0; i < argBoxes.length; i++) {
    final inRow = argRow.children[2 * i];
    _shiftRange(
      ctx,
      argRanges[i].$1,
      argRanges[i].$2,
      wrappedInner.dx + inRow.dx,
      wrappedInner.dy + inRow.dy,
    );
  }
  final drop = MathMetrics.logBaseDrop * em;
  final baseX = name.width;
  // Base baseline 0.25 em BELOW the main baseline.
  final baseAscent = baseBox == null ? 0.0 : baseBox.ascent - drop;
  final baseDescent = baseBox == null ? 0.0 : drop + baseBox.descent;
  final midX = name.width + (baseBox?.width ?? 0);
  final ascent = [
    name.ascent,
    baseAscent,
    wrapped.ascent,
  ].reduce((a, b) => a > b ? a : b);
  final descent = [
    name.descent,
    baseDescent,
    wrapped.descent,
  ].reduce((a, b) => a > b ? a : b);
  if (baseBox != null) {
    _shiftRange(ctx, fromBase, endBase, baseX, ascent + drop - baseBox.ascent);
  }
  final wrapY = ascent - wrapped.ascent;
  for (var i = 0; i < argBoxes.length; i++) {
    _shiftRange(ctx, argRanges[i].$1, argRanges[i].$2, midX, wrapY);
  }
  return FreeBox(
    path: parent,
    children: [
      (box: name, dx: 0, dy: ascent - name.ascent),
      if (baseBox != null)
        (box: baseBox, dx: baseX, dy: ascent + drop - baseBox.ascent),
      (box: wrapped, dx: midX, dy: wrapY),
    ],
    width: midX + wrapped.width,
    ascent: ascent,
    descent: descent,
  );
}

// Chips ----------------------------------------------------------------------

LayoutBox _layoutChip(
  Value value,
  EditorPath parent,
  double scale,
  _Ctx ctx,
  int fracDepth,
) {
  final em = ctx.style.em * scale;
  final pad = MathMetrics.chipPadding * em;
  // Chip contents are atomic: no anchors (text boxes only, no rows).
  final content = _chipContent(
    value,
    parent,
    scale * MathMetrics.chipScale,
    ctx,
  );
  final w = content.width + 2 * pad;
  final h = content.height + 2 * pad;
  return FreeBox(
    path: parent,
    children: [
      (
        box: ChipBgBox(
          path: parent,
          width: w,
          height: h,
          radius: MathMetrics.chipRadius * em,
          background: ctx.style.chipBackground,
        ),
        dx: 0,
        dy: 0,
      ),
      (box: content, dx: pad, dy: pad),
    ],
    width: w,
    ascent: pad + content.ascent,
    descent: pad + content.descent,
  );
}

/// Chip content without anchors: text, fraction or `×10` with a real
/// exponent.
LayoutBox _chipContent(Value value, EditorPath parent, double scale, _Ctx ctx) {
  final formatted = Formatter.format(value, ctx.style.numberFormat);
  final em = ctx.style.em * scale;
  final fraction = formatted.fraction;
  if (fraction != null) {
    final num = _text(fraction.$1.toString(), parent, em, ctx, tabular: true);
    final den = _text(fraction.$2.toString(), parent, em, ctx, tabular: true);
    final sign = formatted.negative ? _text('−', parent, em, ctx) : null;
    final frac = _assembleFraction(num, den, parent, em, ctx);
    if (sign == null) return frac;
    final ascent = sign.ascent > frac.ascent ? sign.ascent : frac.ascent;
    final descent = sign.descent > frac.descent ? sign.descent : frac.descent;
    return FreeBox(
      path: parent,
      children: [
        (box: sign, dx: 0, dy: ascent - sign.ascent),
        (box: frac, dx: sign.width, dy: ascent - frac.ascent),
      ],
      width: sign.width + frac.width,
      ascent: ascent,
      descent: descent,
    );
  }
  final buf = StringBuffer();
  if (formatted.negative) buf.write('−');
  buf.write(
    ctx.style.digitGrouping
        ? _grouped(formatted.integerDigits)
        : formatted.integerDigits,
  );
  if (formatted.fractionDigits.isNotEmpty) {
    buf.write(ctx.style.decimalSeparator);
    buf.write(formatted.fractionDigits);
  }
  final mantissa = _text(buf.toString(), parent, em, ctx, tabular: true);
  final exponent = formatted.exponent;
  if (exponent == null) return mantissa;
  final times = _text('×', parent, em, ctx);
  final ten = _text('10', parent, em, ctx, tabular: true);
  final raise = MathMetrics.supRaise * em;
  final expScale = _supScale(scale);
  final exp = _text(
    '${exponent < 0 ? '−' : ''}${exponent.abs()}',
    parent,
    ctx.style.em * expScale,
    ctx,
    tabular: true,
  );
  final raised = _raised(parent, exp, raise);
  final parts = [mantissa, times, ten, raised];
  final ascent = parts.map((p) => p.ascent).reduce((a, b) => a > b ? a : b);
  final descent = parts.map((p) => p.descent).reduce((a, b) => a > b ? a : b);
  final kids = <FreeChild>[];
  var x = 0.0;
  for (final p in parts) {
    kids.add((box: p, dx: x, dy: ascent - p.ascent));
    x += p.width;
  }
  return FreeBox(
    path: parent,
    children: kids,
    width: x,
    ascent: ascent,
    descent: descent,
  );
}

/// Digit grouping from 5 digits (concept 10.5/M1: groups of three).
String _grouped(String digits) {
  if (digits.length < 5) return digits;
  final buf = StringBuffer();
  final lead = digits.length % 3;
  if (lead > 0) buf.write(digits.substring(0, lead));
  for (var i = lead; i < digits.length; i += 3) {
    if (buf.isNotEmpty) buf.write(' ');
    buf.write(digits.substring(i, i + 3));
  }
  return buf.toString();
}
