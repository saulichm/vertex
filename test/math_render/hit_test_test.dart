import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex_math/vertex_math.dart';
import 'package:vertex/math_render/hit_test.dart';
import 'package:vertex/math_render/layout.dart';
import 'package:vertex/math_render/math_style.dart';

/// M3: caret rectangles and hit test (concept 7.4, 7.7).
void main() {
  const style = MathStyle(
    em: 32,
    text: Color(0xFFF1F2F4),
    secondary: Color(0xFF9AA0A9),
    tertiary: Color(0xFF5D636C),
    signal: Color(0xFF8B9BFF),
    chipBackground: Color(0xFF22252A),
  );

  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  group('caretRect', () {
    test('finds every anchor, throws for an invalid cursor', () {
      final row = MathRow([
        ...chars('1+').nodes,
        FractionNode(numerator: chars('2'), denominator: MathRow([])),
      ]);
      final result = layout(row, style);
      for (final anchor in result.anchors) {
        expect(caretRect(result, anchor.cursor), anchor.rect);
      }
      expect(
        () => caretRect(result, Cursor(EditorPath([]), 99)),
        throwsArgumentError,
      );
    });

    test('caret X grows monotonically in the row', () {
      final row = chars('a+b');
      final result = layout(row, style);
      var prev = double.negativeInfinity;
      for (var i = 0; i <= row.nodes.length; i++) {
        final x = caretRect(result, Cursor(EditorPath([]), i)).left;
        expect(x > prev, isTrue);
        prev = x;
      }
    });
  });

  group('hitTest', () {
    test('the center of an anchor hits its own anchor (unambiguous cases)', () {
      final row = MathRow([
        ...chars('x+').nodes,
        SupNode(exponent: chars('2')),
        ParenNode(content: chars('a')),
      ]);
      final result = layout(row, style);
      _expectNearestRoundtrip(result);
    });

    test('corners: left → start, right → end', () {
      final row = chars('12+34');
      final result = layout(row, style);
      expect(
        hitTest(result, const Offset(-1000, -1000)),
        Cursor(EditorPath([]), 0),
      );
      expect(
        hitTest(result, const Offset(1000, 1000)),
        Cursor(EditorPath([]), row.nodes.length),
      );
    });

    test('a tap in a slot lands in the slot', () {
      final row = MathRow([
        FractionNode(numerator: chars('12'), denominator: chars('34')),
      ]);
      final result = layout(row, style);
      final numAnchor = result.anchors.firstWhere(
        (a) =>
            a.cursor.row == EditorPath([PathStep(0, 0)]) && a.cursor.index == 1,
      );
      final hit = hitTest(result, numAnchor.rect.center);
      expect(hit.row, EditorPath([PathStep(0, 0)]));
    });
  });

  group('properties (seeded)', () {
    const seed = 20261003;
    const cases = 300;

    test('all anchors are valid cursors, the hit test hits them', () {
      final gen = _Gen(Random(seed));
      for (var i = 0; i < cases; i++) {
        final row = gen.row(3);
        final result = layout(row, style);
        final state = EditorState(root: row, cursor: Cursor(EditorPath([]), 0));
        expect(result.anchors, isNotEmpty, reason: 'case $i');
        final seen = <Cursor>{};
        for (final anchor in result.anchors) {
          // Validity against the real model (M2).
          final errors = _cursorErrors(state, anchor.cursor);
          expect(errors, isNull, reason: 'case $i, ${anchor.cursor}');
          expect(seen.add(anchor.cursor), isTrue, reason: 'case $i');
        }
        _expectNearestRoundtrip(result, reason: 'case $i');
        // Determinism: the same point, the same cursor.
        for (final anchor in result.anchors) {
          expect(
            hitTest(result, anchor.rect.center),
            hitTest(result, anchor.rect.center),
          );
        }
      }
    });
  });
}

/// `null` if [cursor] can be set in [state], otherwise an error text.
///
/// The resulting cursor counts: `rejected` also means "unchanged".
String? _cursorErrors(EditorState state, Cursor cursor) {
  final (next, _) = EditorOps.setCursor(state, cursor);
  return next.cursor == cursor ? null : 'rejected: $cursor';
}

/// Checks the hit test contract: unambiguous anchor centers hit their
/// anchor (same geometry); everything else hits a nearest anchor.
void _expectNearestRoundtrip(RowLayout result, {String reason = ''}) {
  CaretAnchor at(Cursor c) => result.anchors.firstWhere((a) => a.cursor == c);
  for (final anchor in result.anchors) {
    final center = anchor.rect.center;
    final containers = [
      for (final a in result.anchors)
        if (a.rect.contains(center)) a,
    ];
    final hit = hitTest(result, center);
    if (containers.length == 1) {
      // Unambiguous: exactly this anchor (same geometry).
      expect(
        caretRect(result, hit),
        anchor.rect,
        reason: '$reason ${anchor.cursor}',
      );
    } else {
      // Ambiguous (nested bands, e.g. the start of a Sup): a
      // containing one wins, but always a valid anchor.
      expect(
        containers.map((a) => a.cursor),
        contains(hit),
        reason: '$reason ${anchor.cursor}',
      );
    }
    // Nearest principle: no anchor is strictly closer than the hit.
    final hitDist = _dist(center, at(hit).rect);
    for (final other in result.anchors) {
      expect(
        hitDist <= _dist(center, other.rect),
        isTrue,
        reason: '$reason ${anchor.cursor} vs ${other.cursor}',
      );
    }
  }
  // Nearest principle for free points too (sample).
  final box = result.box;
  final random = Random(7);
  for (var i = 0; i < 25; i++) {
    final p = Offset(
      random.nextDouble() * box.width * 1.2 - box.width * 0.1,
      random.nextDouble() * box.height * 1.6 - box.height * 0.3,
    );
    final hit = at(hitTest(result, p));
    final hitDist = _dist(p, hit.rect);
    for (final other in result.anchors) {
      expect(
        hitDist <= _dist(p, other.rect),
        isTrue,
        reason: '$reason point $p',
      );
    }
  }
}

double _dist(Offset p, Rect r) {
  final dx = p.dx < r.left
      ? r.left - p.dx
      : (p.dx > r.right ? p.dx - r.right : 0.0);
  final dy = p.dy < r.top
      ? r.top - p.dy
      : (p.dy > r.bottom ? p.dy - r.bottom : 0.0);
  return dx * dx + dy * dy;
}

/// Small row generator (depth limited, all node kinds).
final class _Gen {
  _Gen(this.random);

  final Random random;

  static const _chars = ['0', '1', '2', '7', 'x', 'y', '+', '−', '×', ','];

  MathRow row(int depth) {
    final n = random.nextInt(5);
    return MathRow([for (var i = 0; i < n; i++) node(depth)]);
  }

  MathNode node(int depth) {
    if (depth <= 0) return CharNode(_chars[random.nextInt(_chars.length)]);
    switch (random.nextInt(12)) {
      case 0:
        return CharNode(_chars[random.nextInt(_chars.length)]);
      case 1:
        return SymbolNode(
          SymbolKind.values[random.nextInt(SymbolKind.values.length)],
        );
      case 2:
        return FractionNode(
          numerator: row(depth - 1),
          denominator: row(depth - 1),
        );
      case 3:
        return SupNode(exponent: row(depth - 1));
      case 4:
        return RootNode(
          index: random.nextBool() ? row(depth - 1) : null,
          radicand: row(depth - 1),
        );
      case 5:
        return ParenNode(content: row(depth - 1));
      case 6:
        return AbsNode(content: row(depth - 1));
      case 7:
        return FuncNode(
          function: BuiltinRef(random.nextBool() ? 'sin' : 'log_base'),
          base: random.nextBool() ? row(depth - 1) : null,
          args: [row(depth - 1), if (random.nextBool()) row(depth - 1)],
        );
      case 8:
        return SciExpNode(exponent: row(depth - 1));
      case 9:
        return ValueChipNode(
          value: RationalValue(
            BigInt.from(random.nextInt(200) - 100),
            BigInt.from(random.nextInt(9) + 1),
          ),
        );
      case 10:
        return SupNode(exponent: row(depth - 1));
      default:
        return CharNode(_chars[random.nextInt(_chars.length)]);
    }
  }
}
