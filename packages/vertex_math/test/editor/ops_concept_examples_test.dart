import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Appendix B.4: editor operations, checked via [debugString].
///
/// Notation: `{}` in the concept stands for an empty slot without a
/// cursor, which appears here as `□` (7.2: placeholder); `【…】` marks
/// the marked structure (7.5).
void main() {
  EditorState apply(EditorState s, String op) {
    final (next, feedback) = switch (op) {
      'frac' => EditorOps.insertFraction(s),
      'pow' => EditorOps.insertPower(s),
      'sq' => EditorOps.insertPower(
        s,
        exponent: const MathRow([CharNode('2')]),
        cursorInside: false,
      ),
      'right' => EditorOps.moveRight(s),
      'left' => EditorOps.moveLeft(s),
      'bksp' => EditorOps.backspace(s),
      '(' => EditorOps.insertParen(s),
      ')' => EditorOps.closeParen(s),
      _ => EditorOps.insertChar(s, op),
    };
    expect(feedback, EditFeedback.ok, reason: 'Op $op an ${debugString(s)}');
    return next;
  }

  EditorState run(EditorState start, List<String> ops) {
    var s = start;
    for (final op in ops) {
      s = apply(s, op);
    }
    return s;
  }

  EditorState type(String chars) => run(EditorState.empty(), chars.split(''));

  group('B.4 editor operations', () {
    test('fraction from a numerator', () {
      final s = run(EditorState.empty(), ['1', 'frac', 'x', '+', '2']);
      expect(debugString(s), r'\frac{1}{x+2|}');
    });

    test('fraction encloses the operand', () {
      expect(debugString(run(type('2x'), ['frac'])), r'\frac{2x}{|}');
      expect(debugString(run(type('3+2x'), ['frac'])), r'3+\frac{2x}{|}');
    });

    test('fraction without an operand', () {
      expect(debugString(run(type('3+'), ['frac'])), r'3+\frac{|}{□}');
    });

    test('typing a power', () {
      expect(debugString(run(type('x'), ['pow', '2'])), r'x^{2|}');
    });

    test('leaving the exponent with right', () {
      final start = run(type('x'), ['pow', '2']);
      expect(debugString(run(start, ['right', '+', '1'])), r'x^{2}+1|');
    });

    test('an operator does not leave the exponent', () {
      final start = run(type('x'), ['pow', '2']);
      expect(debugString(run(start, ['+', '1'])), r'x^{2+1|}');
    });

    test('a power without a base creates a placeholder', () {
      expect(debugString(run(EditorState.empty(), ['sq'])), r'\paren{|}^{2}');
    });

    test('backspace enters a structure', () {
      final start = run(type('1'), ['frac', 'x', 'right']);
      expect(debugString(start), r'\frac{1}{x}|');
      expect(debugString(run(start, ['bksp'])), r'\frac{1}{x|}');
    });

    test('backspace jumps to the previous slot', () {
      final start = run(type('1'), ['frac']);
      expect(debugString(run(start, ['bksp'])), r'\frac{1|}{□}');
    });

    test('backspace dissolves a structure with empty following slots', () {
      final start = run(type('1'), ['frac', 'left', 'left']);
      expect(debugString(start), r'\frac{|1}{□}');
      expect(debugString(run(start, ['bksp'])), '|1');
    });

    test('backspace marks and deletes in two steps', () {
      final start = run(type('1'), ['frac', '2', 'left', 'left', 'left']);
      expect(debugString(start), r'\frac{|1}{2}');
      final marked = run(start, ['bksp']);
      expect(debugString(marked), '【${r'\frac{|1}{2}'}】');
      expect(debugString(run(marked, ['bksp'])), '|');
    });

    test('backspace deletes an empty function', () {
      final (start, _) = EditorOps.insertFunc(
        EditorState.empty(),
        const BuiltinRef('sin'),
      );
      expect(debugString(start), r'\sin(|)');
      expect(debugString(run(start, ['bksp'])), '|');
    });

    test('leaving a root with right', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertRoot(s);
      s = run(s, ['x']);
      expect(debugString(s), r'\sqrt{x|}');
      expect(debugString(run(s, ['right'])), r'\sqrt{x}|');
    });

    test('closing a parenthesis and continuing', () {
      final s = run(EditorState.empty(), ['(', '1', ')', '2']);
      expect(debugString(s), r'\paren{1}2|');
    });

    test('second decimal separator rejected', () {
      final start = type('1.5');
      final (next, feedback) = EditorOps.insertChar(start, '.');
      expect(feedback, EditFeedback.rejected);
      expect(next, start);
      expect(debugString(next), '1.5|');
    });
  });
}
