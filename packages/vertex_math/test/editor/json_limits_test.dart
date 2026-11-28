import 'dart:convert';

import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// Stored JSON is untrusted: damaged or hostile documents must fail
/// with [FormatException], never with a stack overflow.
void main() {
  Object? nested(int levels) => jsonDecode(
    '${'{"t":"row","n":[{"t":"paren","c":' * levels}'
    '{"t":"row","n":[]}${'}]}' * levels}',
  );

  group('rowFromJson depth', () {
    test('deep nesting throws FormatException', () {
      for (final levels in [EditorJson.maxDepth + 1, 20000, 100000]) {
        expect(
          () => EditorJson.rowFromJson(nested(levels)),
          throwsFormatException,
          reason: '$levels levels',
        );
      }
    });

    test('nesting up to the parser limit loads', () {
      final row = EditorJson.rowFromJson(nested(Parser.maxDepth));
      expect(row.length, 1);
      expect(EditorJson.rowFromJson(nested(EditorJson.maxDepth)).length, 1);
    });
  });

  group('rowFromJson function nodes', () {
    Object? fn(String id, int args, {bool base = false}) => {
      't': 'row',
      'n': [
        {
          't': 'fn',
          'id': id,
          if (base) 'b': {'t': 'row', 'n': <Object?>[]},
          'a': [
            for (var i = 0; i < args; i++) {'t': 'row', 'n': <Object?>[]},
          ],
        },
      ],
    };

    test('shapes the editor produces load', () {
      for (final json in [
        fn('sin', 1),
        fn('nCr', 2),
        fn('rand', 0),
        fn('abs', 1),
        fn('user:f', 1),
        fn('log_base', 1, base: true),
      ]) {
        expect(EditorJson.rowFromJson(json).length, 1);
      }
    });

    test('unknown ids, bad names and wrong arities are rejected', () {
      for (final json in [
        fn('sec', 1),
        fn('x) + evil(', 1),
        fn('sqrt', 1),
        fn('user:', 1),
        fn('user:sin', 1),
        fn('user:F', 1),
        fn('user:1', 1),
        fn('sin', 0),
        fn('sin', 2),
        fn('sin', 1, base: true),
        fn('user:f', 0),
        fn('user:f', 1, base: true),
        fn('log_base', 1),
        fn('log_base', 2),
        fn('log_base', 0, base: true),
      ]) {
        expect(
          () => EditorJson.rowFromJson(json),
          throwsFormatException,
          reason: '$json',
        );
      }
    });
  });
}
