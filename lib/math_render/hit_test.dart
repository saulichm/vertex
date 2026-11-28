import 'package:flutter/material.dart';
import 'package:vertex_math/vertex_math.dart';

import 'layout.dart';

/// Caret rectangle for [cursor] in [layout] (absolute).
///
/// Throws [ArgumentError] if [cursor] is not a valid position; callers
/// only ask for valid cursors (all of them are in [RowLayout.anchors]).
Rect caretRect(RowLayout layout, Cursor cursor) {
  final rect = tryCaretRect(layout, cursor);
  if (rect != null) return rect;
  throw ArgumentError.value(cursor, 'cursor', 'Unknown cursor position');
}

/// Like [caretRect], but `null` for a cursor the layout does not know
/// (a layout that is one frame behind the editor state).
Rect? tryCaretRect(RowLayout layout, Cursor cursor) {
  for (final anchor in layout.anchors) {
    if (anchor.cursor == cursor) return anchor.rect;
  }
  return null;
}

/// Closest valid cursor position to [point] (concept 7.4).
///
/// Every returned position is valid: it comes from [RowLayout.anchors],
/// which the layout builds completely.
Cursor hitTest(RowLayout layout, Offset point) {
  var best = layout.anchors.first;
  var bestDist = _squaredDistance(point, best.rect);
  for (var i = 1; i < layout.anchors.length; i++) {
    final dist = _squaredDistance(point, layout.anchors[i].rect);
    if (dist < bestDist) {
      best = layout.anchors[i];
      bestDist = dist;
    }
  }
  return best.cursor;
}

double _squaredDistance(Offset p, Rect r) {
  final dx = p.dx < r.left
      ? r.left - p.dx
      : (p.dx > r.right ? p.dx - r.right : 0.0);
  final dy = p.dy < r.top
      ? r.top - p.dy
      : (p.dy > r.bottom ? p.dy - r.bottom : 0.0);
  return dx * dx + dy * dy;
}
