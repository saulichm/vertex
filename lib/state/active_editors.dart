import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Editor target of the keypad (concept 10.9, 5.3).
enum EditorTarget {
  /// Calculator input.
  calculator,

  /// Definition editor in the library detail (M5).
  detail,

  /// Function editor in the graph sheet (M6, live).
  graph,

  /// Range fields in the graph sheet (M6, numeric).
  range,

  /// Table fields start/step (M7, numeric).
  table,

  /// Coordinates of the point on a curve (numeric).
  point,
}

/// An open editor's hold on the hardware keyboard, see
/// [ActiveEditors.claim].
final class EditorClaim {
  EditorClaim._(this.target);

  /// The claimed editor.
  final EditorTarget target;

  /// Tells whether the editor can be typed into right now (`null`:
  /// always). An editor under a sheet or on a hidden page cannot.
  bool Function()? isReachable;
}

/// Editors with an open keypad, in the order they opened. The hardware
/// keyboard types into the last one that can be reached, into the
/// calculator if there is none.
///
/// An editor claims the keyboard when its keypad appears and releases it
/// when the keypad goes away (`VertexKeypad` does both). Closing an
/// editor therefore returns to whatever was active before, also when
/// editors nest (graph editor → library → detail) and whatever the
/// order they close in.
///
/// On-screen keys do not come through here: every keypad addresses the
/// editor of its own host (`EditorScope`).
///
/// A plain object rather than provider state: nothing rebuilds on a
/// change, and claims are made and released while widgets mount and
/// unmount, when provider state must not change.
final class ActiveEditors {
  final List<EditorClaim> _claims = [];

  /// Makes [target] the active editor until the claim is released.
  EditorClaim claim(EditorTarget target) {
    final claim = EditorClaim._(target);
    _claims.add(claim);
    return claim;
  }

  /// Ends [claim]; the editor claimed before it is active again. No
  /// effect for a claim that was already released.
  void release(EditorClaim claim) => _claims.remove(claim);

  /// Editor the hardware keyboard types into.
  EditorTarget get target {
    for (final claim in _claims.reversed) {
      if (claim.isReachable?.call() ?? true) return claim.target;
    }
    return EditorTarget.calculator;
  }
}

/// Open editors (see [ActiveEditors]).
final activeEditorsProvider = Provider<ActiveEditors>((ref) => ActiveEditors());
