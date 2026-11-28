import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/widgets/vx_snackbar.dart';

/// The keypads that are in the tree; every `VertexKeypad` registers
/// itself while it is mounted.
///
/// Answers where a message can float without covering keys
/// ([frontmostTop], used by [KeypadSnackbarInset]). A plain object
/// rather than provider state: keypads come and go while widgets mount
/// and unmount, when provider state must not change.
final class MountedKeypads {
  final List<BuildContext> _keypads = [];

  /// Registers the keypad whose outermost render box belongs to
  /// [context].
  void add(BuildContext context) => _keypads.add(context);

  /// Removes a keypad registered with [add].
  void remove(BuildContext context) => _keypads.remove(context);

  /// Top edge (global y) of the keys of the frontmost keypad that can
  /// be touched in the view [viewId], `null` if there is none.
  ///
  /// A keypad on a hidden page or under the barrier of a sheet or
  /// dialog does not count: the calculator keypad stays in the tree
  /// while the graph is shown and under every sheet. With several
  /// keypads the one that is painted last wins.
  double? frontmostTop(int? viewId) {
    Element? front;
    RenderBox? frontBox;
    for (final context in _keypads) {
      if (!context.mounted) continue;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize || !box.attached) continue;
      if (viewId != null && !_reachable(box, viewId)) continue;
      final element = context as Element;
      if (front == null || _paintedAfter(element, front)) {
        front = element;
        frontBox = box;
      }
    }
    if (frontBox == null) return null;
    return _keysOf(frontBox).localToGlobal(Offset.zero).dy;
  }

  /// The box that holds the keys of [keypad] ([KeypadKeys]); the keypad
  /// itself if it is filled with keys.
  static RenderBox _keysOf(RenderBox keypad) {
    RenderBox? keys;
    void visit(RenderObject node) {
      if (keys != null) return;
      if (node is _RenderKeypadKeys) {
        keys = node;
      } else {
        node.visitChildren(visit);
      }
    }

    visit(keypad);
    return keys ?? keypad;
  }

  /// `true` if a tap can reach [box]: it is not hidden and not covered
  /// by the barrier of a sheet or dialog. Sampled at several points,
  /// because the keypad has gaps between its keys.
  static bool _reachable(RenderBox box, int viewId) {
    for (final fx in const [0.25, 0.5, 0.75]) {
      for (final fy in const [0.25, 0.5, 0.75]) {
        final point = box.localToGlobal(
          Offset(box.size.width * fx, box.size.height * fy),
        );
        final result = HitTestResult();
        WidgetsBinding.instance.hitTestInView(result, point, viewId);
        if (result.path.any((entry) => entry.target == box)) return true;
      }
    }
    return false;
  }

  /// `true` if [a] comes after [b] in a depth-first walk of the element
  /// tree (later routes and later children are painted in front).
  static bool _paintedAfter(Element a, Element b) {
    final pathA = _pathFromRoot(a);
    final pathB = _pathFromRoot(b);
    var i = 0;
    while (i < pathA.length &&
        i < pathB.length &&
        identical(pathA[i], pathB[i])) {
      i++;
    }
    // One contains the other (keypads do not nest): the inner one is
    // visited later.
    if (i == pathA.length) return false;
    if (i == pathB.length) return true;
    if (i == 0) return false;
    var after = false;
    var decided = false;
    pathA[i - 1].visitChildElements((child) {
      if (decided) return;
      if (identical(child, pathA[i])) {
        decided = true;
      } else if (identical(child, pathB[i])) {
        after = true;
        decided = true;
      }
    });
    return after;
  }

  static List<Element> _pathFromRoot(Element element) {
    final path = <Element>[element];
    element.visitAncestorElements((ancestor) {
      path.add(ancestor);
      return true;
    });
    return path.reversed.toList();
  }
}

/// Marks the keys of a keypad that can be given more height than its
/// keys need: the surplus stays free above them, and a message may
/// float there.
class KeypadKeys extends SingleChildRenderObjectWidget {
  const KeypadKeys({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKeypadKeys();
}

class _RenderKeypadKeys extends RenderProxyBox {}

/// Keypads in the tree (see [MountedKeypads]).
final mountedKeypadsProvider = Provider<MountedKeypads>(
  (ref) => MountedKeypads(),
);

/// Lets messages below it float above the keypad instead of covering
/// its keys ([VxSnackbarInset]). Sits above the navigator, so sheets
/// and dialogs are covered as well.
class KeypadSnackbarInset extends ConsumerWidget {
  const KeypadSnackbarInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keypads = ref.watch(mountedKeypadsProvider);
    return VxSnackbarInset(
      obstacleTop: () => keypads.frontmostTop(View.maybeOf(context)?.viewId),
      child: child,
    );
  }
}
