import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  EditorState typed(String text) {
    var s = EditorState.empty();
    for (final c in text.split('')) {
      s = EditorOps.insertChar(s, c).$1;
    }
    return s;
  }

  String linear(EditorState s) =>
      (toLinear(s.root) as Ok<String, MathError>).value;

  group('two-argument functions adopt the operand on the left', () {
    for (final id in ['nCr', 'nPr', 'mod', 'div', 'gcd', 'lcm', 'min', 'max']) {
      test('10 + $id + 3', () {
        final (s, feedback) = EditorOps.insertFunc(
          typed('10'),
          BuiltinRef(id),
          adoptOperand: true,
        );
        expect(feedback, EditFeedback.ok);
        final node = s.root[0] as FuncNode;
        expect(s.root.length, 1);
        expect(node.args[0], MathRow(const [CharNode('1'), CharNode('0')]));
        expect(node.args[1].isEmpty, isTrue);
        // The cursor waits in the second argument.
        expect(s.cursor, Cursor(EditorPath([PathStep(0, 1)]), 0));
        final done = EditorOps.insertChar(s, '3').$1;
        expect(debugString(done), contains('10'));
        expect(
          (done.root[0] as FuncNode).args[1],
          MathRow(const [CharNode('3')]),
        );
      });
    }

    test('only the operand after the last operator is taken', () {
      final (s, _) = EditorOps.insertFunc(
        typed('2+10'),
        const BuiltinRef('nCr'),
        adoptOperand: true,
      );
      expect(s.root.length, 3);
      expect(
        (s.root[2] as FuncNode).args[0],
        MathRow(const [CharNode('1'), CharNode('0')]),
      );
      expect(linear(EditorOps.insertChar(s, '3').$1), '2+nCr(10, 3)');
    });

    test('nothing on the left: the empty template stays', () {
      final (s, _) = EditorOps.insertFunc(
        typed('2+'),
        const BuiltinRef('mod'),
        adoptOperand: true,
      );
      final node = s.root[2] as FuncNode;
      expect(node.args.every((a) => a.isEmpty), isTrue);
      expect(s.cursor, Cursor(EditorPath([PathStep(2, 0)]), 0));
    });

    test('one-argument functions and log_base never adopt', () {
      for (final id in ['sin', 'log_base']) {
        final (s, _) = EditorOps.insertFunc(
          typed('10'),
          BuiltinRef(id),
          adoptOperand: true,
        );
        expect(s.root.length, 3, reason: id);
        expect(s.cursor, Cursor(EditorPath([PathStep(2, 0)]), 0), reason: id);
      }
    });

    test('without the flag the template stays empty', () {
      final (s, _) = EditorOps.insertFunc(typed('10'), const BuiltinRef('nCr'));
      expect(s.root.length, 3);
    });
  });
}
