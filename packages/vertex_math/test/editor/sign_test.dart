import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  EditorState type(String text) {
    var state = EditorState.empty();
    for (final char in text.split('')) {
      (state, _) = EditorOps.insertChar(state, char);
    }
    return state;
  }

  for (final (input, output) in [
    ('', '−'),
    ('5', '−5'),
    ('−5', '5'),
    ('2+3', '2−3'),
    ('2−3', '2+3'),
    ('2×3', '2×−3'),
    ('2×−3', '2×3'),
    ('2+', '2+−'),
  ]) {
    test('± on $input gives $output', () {
      final (next, feedback) = EditorOps.toggleSign(type(input));
      expect(feedback, EditFeedback.ok);
      expect(debugString(next), '$output|');
    });
  }

  test('± inside a number changes its sign and keeps the cursor position', () {
    var state = type('123');
    (state, _) = EditorOps.setCursor(state, Cursor(EditorPath(), 1));
    final (negative, _) = EditorOps.toggleSign(state);
    expect(debugString(negative), '−1|23');
    final (positive, _) = EditorOps.toggleSign(negative);
    expect(positive, state);
  });

  test('± only affects the active function parameter', () {
    var state = EditorState.empty();
    (state, _) = EditorOps.insertFunc(state, const BuiltinRef('sin'));
    (state, _) = EditorOps.insertChar(state, '3');
    (state, _) = EditorOps.insertChar(state, '0');
    final (negative, _) = EditorOps.toggleSign(state);
    expect(debugString(negative), r'\sin(−30|)');
    final (positive, _) = EditorOps.toggleSign(negative);
    expect(positive, state);
  });
}
