import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../../design/colors.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/vx_icons.dart';
import '../../l10n/src/app_localizations.dart';
import '../../state/graph.dart';
import '../../state/workspace.dart';
import 'function_panel.dart';

/// Height of the half detent for an empty list: handle 24 + hint 52 +
/// "Add function" 44 + list margin 16 (concept 5.2).
const double functionSheetEmptyHeight = 136;

/// Resting height of the sheet at the half detent (concept 5.2).
///
/// With a measured [contentHeight] (list rows plus "Add function", see
/// [functionSheetContentProvider]) the sheet is as tall as its content,
/// capped at half of [fullH]; a longer list scrolls. Before the first
/// measurement: 45 % of [fullH], for an empty list only
/// [functionSheetEmptyHeight].
///
/// The canvas also uses it as the obscured height: the standard
/// viewport centers the origin above it (concept 8.2).
double functionSheetRestingHeight(
  double fullH, {
  required bool empty,
  double? contentHeight,
}) {
  if (contentHeight != null) {
    return math.min(fullH * 0.5, _handleHeight + contentHeight);
  }
  final half = fullH * 0.45;
  return empty ? math.min(half, functionSheetEmptyHeight) : half;
}

/// Space kept between the x axis and the edit sheet.
const double _axisClearance = 24;

/// Height of the drag handle on top of the sheet.
const double _handleHeight = 24;

/// Measured height of the function list content (`null` before the
/// first layout). Written by the list in the sheet.
final functionSheetContentProvider =
    NotifierProvider<FunctionSheetContentNotifier, double?>(
      FunctionSheetContentNotifier.new,
    );

/// See [functionSheetContentProvider].
final class FunctionSheetContentNotifier extends Notifier<double?> {
  @override
  double? build() => null;

  /// Applies [height] (only on change).
  void set(double height) {
    if (state != height) state = height;
  }
}

/// Function list sheet with three detents (concept 5.2): peek (88 dp,
/// chips), half (45 %, list; empty: only hint + "Add"), edit (editor +
/// keypad, live).
///
/// A persistent panel above the canvas (not a modal sheet); the empty
/// area above it lets touches through to the canvas.
class FunctionListSheet extends ConsumerStatefulWidget {
  const FunctionListSheet({super.key});

  @override
  ConsumerState<FunctionListSheet> createState() => _FunctionListSheetState();
}

enum _Detent { peek, half, edit }

/// Minimum layout height of the edit detent (handle 24 + editor 72 +
/// keypad body 224): below it the content is clipped, not squeezed.
const double _editMinH = 320;

class _FunctionListSheetState extends ConsumerState<FunctionListSheet>
    with SingleTickerProviderStateMixin {
  _Detent _detent = _Detent.half;

  /// Current sheet height. A notifier: the spring and the drag change
  /// it every frame, and only the positioning listens, not the content
  /// (function rows with their formulas, or the keypad).
  final ValueNotifier<double> _heightNotifier = ValueNotifier<double>(0);
  double get _height => _heightNotifier.value;
  set _height(double value) => _heightNotifier.value = value;
  double _fullH = 0;

  /// List empty (half detent compact, see [functionSheetRestingHeight]).
  bool _empty = false;

  /// Measured list content ([functionSheetContentProvider]).
  double? _contentHeight;
  late final AnimationController _snap =
      AnimationController.unbounded(vsync: this)..addListener(() {
        if (mounted) _height = _snap.value;
      });

  /// Editing active (for [dispose], which must not use `ref`).
  bool _editing = false;
  late final GraphEditNotifier _editNotifier;

  @override
  void initState() {
    super.initState();
    _editNotifier = ref.read(graphEditProvider.notifier);
  }

  @override
  void dispose() {
    // The sheet leaves the tree when the layout changes to the sidebar:
    // that ends editing (valid states have been applied live; the
    // invalid rest is discarded).
    if (_editing) _editNotifier.stop();
    _snap.dispose();
    _heightNotifier.dispose();
    super.dispose();
  }

  double _heightFor(_Detent detent, double fullH) {
    switch (detent) {
      case _Detent.peek:
        return 88;
      case _Detent.half:
        return functionSheetRestingHeight(
          fullH,
          empty: _empty,
          contentHeight: _contentHeight,
        );
      case _Detent.edit:
        final maxH = math.max(280.0, fullH - 64);
        final tall = (fullH - 128).clamp(280.0, maxH);
        // Keep the x axis of the standard view in sight while editing
        // (it sits in the middle above the resting sheet), as far as the
        // editor's minimum height allows: otherwise the "live" curve
        // changes behind the sheet.
        final rest = _heightFor(_Detent.half, fullH);
        final axisLimit = (fullH + rest) / 2 - _axisClearance;
        return math.max(math.min(tall, axisLimit), math.min(tall, _editMinH));
    }
  }

  /// Allowed detents (edit only while editing, otherwise there would
  /// be an editor without a target).
  List<_Detent> get _allowed => ref.read(graphEditProvider).name != null
      ? _Detent.values
      : [_Detent.peek, _Detent.half];

  void _snapTo(_Detent detent, [double velocity = 0]) {
    if (!_allowed.contains(detent)) detent = _Detent.half;
    if (detent != _Detent.edit && ref.read(graphEditProvider).name != null) {
      // Leaving "edit" ends editing (valid intermediate states have
      // already been applied live).
      ref.read(graphEditProvider.notifier).stop();
    }
    setState(() => _detent = detent);
    // Reduced motion: snap immediately instead of springing (concept 9.9).
    if (VxMotion.reducedMotion(context)) {
      _snap.stop();
      _height = _heightFor(detent, _fullH);
      return;
    }
    _snap.animateWith(
      SpringSimulation(
        VxMotion.sheetSpring,
        _height,
        _heightFor(detent, _fullH),
        velocity,
      ),
    );
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _snap.stop();
    final maxH = _heightFor(_allowed.last, _fullH);
    _height = (_height - details.delta.dy).clamp(88, maxH);
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = -details.velocity.pixelsPerSecond.dy;
    final allowed = _allowed;
    var nearest = allowed.first;
    var best = double.infinity;
    for (final detent in allowed) {
      final dist = (_height - _heightFor(detent, _fullH)).abs();
      if (dist < best) {
        best = dist;
        nearest = detent;
      }
    }
    // A fast swipe jumps one detent further.
    if (velocity > 800) {
      nearest =
          allowed[(allowed.indexOf(nearest) + 1).clamp(0, allowed.length - 1)];
    } else if (velocity < -800) {
      nearest =
          allowed[(allowed.indexOf(nearest) - 1).clamp(0, allowed.length - 1)];
    }
    _snapTo(nearest, velocity.clamp(-4000, 4000));
  }

  @override
  Widget build(BuildContext context) {
    listenGraphEditing(
      ref,
      onEditingChanged: (editing) {
        _editing = editing;
        if (editing) {
          _snapTo(_Detent.edit);
        } else if (_detent == _Detent.edit) {
          _snapTo(_Detent.half);
        }
      },
    );
    final functions = ref.watch(workspaceProvider.select((w) => w.functions));
    final edit = ref.watch(graphEditProvider);
    final contentHeight = ref.watch(functionSheetContentProvider);
    if (functions.isEmpty != _empty || contentHeight != _contentHeight) {
      _empty = functions.isEmpty;
      _contentHeight = contentHeight;
      // The half detent changes its height (rows added or removed):
      // spring again.
      if (_fullH > 0 && _detent == _Detent.half) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _detent == _Detent.half) _snapTo(_Detent.half);
        });
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final fullH = constraints.maxHeight;
        if (fullH != _fullH) {
          _fullH = fullH;
          _height = _heightFor(_detent, fullH);
        }
        final colors = VxColors.of(context);
        final body = _SheetBody(
          detent: _detent,
          functions: functions,
          edit: edit,
          onDragUpdate: _onDragUpdate,
          onDragEnd: _onDragEnd,
          onToggle: (name) => toggleFunction(ref, context, name),
          onEdit: (name) => startGraphEdit(
            ref,
            name,
            isNew: false,
            body: functions[name]?.body,
          ),
          onAdd: () => addFunction(ref, context),
          onDelete: (name) => deleteFunction(ref, context, name),
          onDuplicate: (name) => duplicateFunction(ref, context, name),
        );
        return ValueListenableBuilder<double>(
          valueListenable: _heightNotifier,
          // The content is built once per rebuild of the sheet, not per
          // animation frame.
          child: body,
          builder: (context, height, child) {
            // Content aligned to the bottom, clipped at the top: heights
            // on the way never squeeze the keypad (no overflow), they
            // fade in.
            final contentH = _detent == _Detent.edit
                ? math.max(height, _editMinH)
                : height;
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: height,
                  child: Container(
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      color: colors.surface1,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(VxTokens.radiusSheet),
                      ),
                      border: Border(top: BorderSide(color: colors.hairline)),
                      boxShadow: [
                        BoxShadow(
                          color: colors.bg.withValues(alpha: 0.6),
                          blurRadius: 16,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: OverflowBox(
                      minHeight: contentH,
                      maxHeight: contentH,
                      alignment: Alignment.bottomCenter,
                      child: child,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SheetBody extends StatelessWidget {
  const _SheetBody({
    required this.detent,
    required this.functions,
    required this.edit,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onToggle,
    required this.onEdit,
    required this.onAdd,
    required this.onDelete,
    required this.onDuplicate,
  });

  final _Detent detent;
  final Map<String, FunctionDef> functions;
  final GraphEditState edit;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;
  final void Function(String name) onToggle;
  final void Function(String name) onEdit;
  final VoidCallback onAdd;
  final void Function(String name) onDelete;
  final void Function(String name) onDuplicate;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Handle(onDragUpdate: onDragUpdate, onDragEnd: onDragEnd),
        Expanded(
          child: switch (detent) {
            _Detent.peek => _PeekRow(
              functions: functions,
              onToggle: onToggle,
              onAdd: onAdd,
              onDragUpdate: onDragUpdate,
              onDragEnd: onDragEnd,
            ),
            _Detent.half => FunctionListView(
              reportContentHeight: true,
              functions: functions,
              edit: edit,
              onToggle: onToggle,
              onEdit: onEdit,
              onAdd: onAdd,
              onDelete: onDelete,
              onDuplicate: onDuplicate,
            ),
            _Detent.edit => EditPaneView(
              edit: edit,
              onDragUpdate: onDragUpdate,
              onDragEnd: onDragEnd,
            ),
          },
        ),
      ],
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle({required this.onDragUpdate, required this.onDragEnd});

  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('graphSheetHandle'),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onDragUpdate,
      onVerticalDragEnd: onDragEnd,
      child: SizedBox(
        // Full width: the whole top edge drags, not only the pill.
        width: double.infinity,
        height: _handleHeight,
        child: Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: VxColors.of(context).text3.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _PeekRow extends StatelessWidget {
  const _PeekRow({
    required this.functions,
    required this.onToggle,
    required this.onAdd,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final Map<String, FunctionDef> functions;
  final void Function(String name) onToggle;
  final VoidCallback onAdd;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onDragUpdate,
      onVerticalDragEnd: onDragEnd,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: VxTokens.space16,
          vertical: VxTokens.space8,
        ),
        children: [
          for (final def in functions.values)
            Padding(
              padding: const EdgeInsets.only(right: VxTokens.space8),
              child: _Chip(
                name: def.name,
                color: colors.functionColor(def.colorIndex),
                dimmed: !def.visible,
                onTap: () => onToggle(def.name),
              ),
            ),
          _AddChip(onAdd: onAdd),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.name,
    required this.color,
    required this.dimmed,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: VxTokens.space12),
          decoration: BoxDecoration(
            color: colors.surface2,
            borderRadius: BorderRadius.circular(VxTokens.radiusChip),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dimmed ? Colors.transparent : color,
                  shape: BoxShape.circle,
                  border: dimmed ? Border.all(color: colors.text3) : null,
                ),
              ),
              const SizedBox(width: VxTokens.space8),
              Text(
                name,
                style: VxType.body.copyWith(
                  fontStyle: FontStyle.italic,
                  color: dimmed ? colors.text3 : colors.text1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddChip extends StatelessWidget {
  const _AddChip({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = VxColors.of(context);
    return Semantics(
      button: true,
      label: AppLocalizations.of(context).graphAddFunction,
      child: GestureDetector(
        onTap: onAdd,
        child: Container(
          width: 48,
          decoration: BoxDecoration(
            color: colors.surface2,
            borderRadius: BorderRadius.circular(VxTokens.radiusChip),
          ),
          child: VxIcon(VxIconKind.plus, size: 18, color: colors.text2),
        ),
      ),
    );
  }
}
