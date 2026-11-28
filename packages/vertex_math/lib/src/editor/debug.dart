import '../foundation/function_ref.dart';
import '../foundation/path.dart';
import 'cursor.dart';
import 'nodes.dart';
import 'state.dart';

/// Readable debug representation of an editor state (for tests).
///
/// Notation (based on B.4): the cursor is `|`, empty slots without a
/// cursor are `□`, fractions `\frac{num}{den}`, powers `^{exp}`,
/// parentheses `\paren{…}`, absolute values `\abs{…}`, functions
/// `\name(arg;…)` or `\log_{base}(…)`, roots `\sqrt{…}` or
/// `\sqrt[i]{…}`, powers of ten `×10^{…}`, chips `⟦value⟧`. A marked
/// structure (7.5) is shown in `【…】`.
String debugString(EditorState s) {
  final marked = s.markedStructure;
  final markedNode = marked == null || marked.isRoot
      ? null
      : (
          EditorPath(marked.steps.sublist(0, marked.steps.length - 1)),
          marked.steps.last.nodeIndex,
        );
  return _row(s.root, EditorPath(), s.cursor, markedNode);
}

String _row(
  MathRow row,
  EditorPath path,
  Cursor cursor,
  (EditorPath, int)? markedNode,
) {
  final cursorIndex = cursor.row == path ? cursor.index : -1;
  final buf = StringBuffer();
  for (var i = 0; i <= row.length; i++) {
    if (i == cursorIndex) buf.write('|');
    if (i == row.length) break;
    final text = _node(row[i], path, i, cursor, markedNode);
    if (markedNode != null && markedNode.$1 == path && markedNode.$2 == i) {
      buf.write('【$text】');
    } else {
      buf.write(text);
    }
  }
  return buf.toString();
}

String _node(
  MathNode node,
  EditorPath path,
  int nodeIndex,
  Cursor cursor,
  (EditorPath, int)? markedNode,
) {
  String slot(MathRow row, int slotIndex) {
    if (row.isEmpty &&
        cursor.row != path.child(PathStep(nodeIndex, slotIndex))) {
      return '□';
    }
    return _row(
      row,
      path.child(PathStep(nodeIndex, slotIndex)),
      cursor,
      markedNode,
    );
  }

  return switch (node) {
    CharNode(:final char) => char,
    SymbolNode(:final kind) => switch (kind) {
      SymbolKind.pi => 'π',
      SymbolKind.e => 'e',
      SymbolKind.ans => 'ans',
      SymbolKind.assign => '≔',
      SymbolKind.degree => '°',
      SymbolKind.percent => '%',
      SymbolKind.factorial => '!',
    },
    FractionNode(:final whole, :final numerator, :final denominator) =>
      '${whole == null ? '' : '${slot(whole, 0)} '}\\frac{${slot(numerator, whole == null ? 0 : 1)}}{${slot(denominator, whole == null ? 1 : 2)}}',
    SupNode(:final exponent) => '^{${slot(exponent, 0)}}',
    RootNode(:final index, :final radicand) =>
      index == null
          ? '\\sqrt{${slot(radicand, 0)}}'
          : '\\sqrt[${slot(index, 0)}]{${slot(radicand, 1)}}',
    ParenNode(:final content) => '\\paren{${slot(content, 0)}}',
    AbsNode(:final content) => '\\abs{${slot(content, 0)}}',
    FuncNode(:final function, :final base, :final args) =>
      '\\${_funcName(function)}${base == null ? '' : '_{${slot(base, 0)}}'}'
          '(${_funcArgs(base, args, slot)})',
    SciExpNode(:final exponent) => '×10^{${slot(exponent, 0)}}',
    ValueChipNode(:final value) => '⟦$value⟧',
  };
}

String _funcName(FunctionRef function) => switch (function) {
  BuiltinRef(:final id) => id,
  UserFunctionRef(:final name) => name,
};

String _funcArgs(
  MathRow? base,
  List<MathRow> args,
  String Function(MathRow, int) slot,
) {
  final shift = base == null ? 0 : 1;
  return [for (var i = 0; i < args.length; i++) slot(args[i], i + shift)]
      .join(';');
}
