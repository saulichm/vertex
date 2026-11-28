import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Sys input: digits in the selected number system, prefix as a unit.
void main() {
  EditorState digits(EditorState s, String chars, int radix) {
    var cur = s;
    for (final c in chars.split('')) {
      final (next, feedback) = EditorOps.insertBaseDigit(cur, c, radix);
      expect(feedback, EditFeedback.ok, reason: 'digit $c');
      cur = next;
    }
    return cur;
  }

  EditorState type(EditorState s, String chars) {
    var cur = s;
    for (final c in chars.split('')) {
      (cur, _) = EditorOps.insertChar(cur, c);
    }
    return cur;
  }

  group('insertBaseDigit', () {
    test('starts a literal with the prefix and then appends', () {
      final s = digits(EditorState.empty(), 'FF', 16);
      expect(debugString(s), '0xff|');
      expect(debugString(digits(EditorState.empty(), '101', 2)), '0b101|');
      expect(debugString(digits(EditorState.empty(), '17', 8)), '0o17|');
    });

    test('every literal after an operator gets its prefix', () {
      var s = digits(EditorState.empty(), 'a', 16);
      s = type(s, '+');
      s = digits(s, '1', 16);
      expect(debugString(s), '0xa+0x1|');
    });

    test('decimal like insertChar, letters rejected', () {
      final s = digits(EditorState.empty(), '42', 10);
      expect(debugString(s), '42|');
      expect(EditorOps.insertBaseDigit(s, 'a', 10).$2, EditFeedback.rejected);
    });

    test('digits outside the base rejected', () {
      final s = EditorState.empty();
      expect(EditorOps.insertBaseDigit(s, '2', 2).$2, EditFeedback.rejected);
      expect(EditorOps.insertBaseDigit(s, '8', 8).$2, EditFeedback.rejected);
      expect(EditorOps.insertBaseDigit(s, 'g', 16).$2, EditFeedback.rejected);
      final bin = digits(EditorState.empty(), '1', 2);
      expect(EditorOps.insertBaseDigit(bin, '2', 2).$2, EditFeedback.rejected);
    });

    test('inside another literal its base counts', () {
      final s = digits(EditorState.empty(), '1', 2);
      expect(EditorOps.insertBaseDigit(s, 'f', 16).$2, EditFeedback.rejected);
      expect(debugString(EditorOps.insertBaseDigit(s, '0', 16).$1), '0b10|');
    });

    test('no merging with a neighboring number or name', () {
      final after = type(EditorState.empty(), '12');
      expect(
        EditorOps.insertBaseDigit(after, 'f', 16).$2,
        EditFeedback.rejected,
      );
      var before = type(EditorState.empty(), 'a');
      (before, _) = EditorOps.moveLeft(before);
      expect(
        EditorOps.insertBaseDigit(before, 'f', 16).$2,
        EditFeedback.rejected,
      );
    });

    test('result is computed through the tokenizer', () {
      var s = digits(EditorState.empty(), 'ff', 16);
      s = type(s, '+');
      s = digits(s, '1', 16);
      final tokens = tokenizeRow(s.root);
      expect(tokens, isA<Ok<List<Token>, MathError>>());
    });
  });

  group('backspaceLiteral', () {
    test('the only digit takes the prefix with it', () {
      final s = digits(EditorState.empty(), 'f', 16);
      final (next, feedback) = EditorOps.backspaceLiteral(s, radix: 16);
      expect(feedback, EditFeedback.ok);
      expect(debugString(next), '|');
      // In decimal too: nobody wants a leftover `0x`.
      expect(debugString(EditorOps.backspaceLiteral(s).$1), '|');
    });

    test('further digits are deleted one by one', () {
      final s = digits(EditorState.empty(), 'ff', 16);
      expect(debugString(EditorOps.backspaceLiteral(s, radix: 16).$1), '0xf|');
    });

    test('a bare prefix only goes as a unit with base input', () {
      var s = type(EditorState.empty(), '2+');
      (s, _) = EditorOps.insertRow(
        s,
        const MathRow([CharNode('0'), CharNode('x')]),
      );
      expect(debugString(EditorOps.backspaceLiteral(s, radix: 16).$1), '2+|');
      expect(debugString(EditorOps.backspaceLiteral(s).$1), '2+0|');
    });

    test('a prefix before digits stays', () {
      var s = digits(EditorState.empty(), 'ff', 16);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      final (next, feedback) = EditorOps.backspaceLiteral(s, radix: 16);
      expect(feedback, EditFeedback.rejected);
      expect(next, s);
    });

    test('the 0 of a prefix before digits stays', () {
      var s = digits(EditorState.empty(), 'ff', 16);
      (s, _) = EditorOps.setCursor(s, Cursor(EditorPath(), 1));
      expect(debugString(s), '0|xff');
      for (final radix in [10, 16]) {
        final (next, feedback) = EditorOps.backspaceLiteral(s, radix: radix);
        expect(feedback, EditFeedback.rejected, reason: 'radix $radix');
        expect(next, s);
      }
      // A bare prefix has no digits to protect.
      var bare = type(EditorState.empty(), '0x');
      (bare, _) = EditorOps.moveLeft(bare);
      expect(debugString(EditorOps.backspaceLiteral(bare).$1), '|x');
    });

    test('outside literals like backspace', () {
      final s = type(EditorState.empty(), '12');
      expect(EditorOps.backspaceLiteral(s, radix: 16), EditorOps.backspace(s));
    });
  });

  group('baseLiteralSpans', () {
    test('finds literals with and without digits', () {
      final row = type(EditorState.empty(), '0xff+10+0b').root;
      expect(baseLiteralSpans(row), [
        (start: 0, end: 4, radix: 16),
        (start: 8, end: 10, radix: 2),
      ]);
    });

    test('0 in the middle of a number does not start a literal', () {
      final row = type(EditorState.empty(), '10x').root;
      expect(baseLiteralSpans(row), isEmpty);
    });
  });
}
