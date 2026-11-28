import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Directed tests of all [EditorOps]: feedback, edge cases, navigation,
/// mark life cycle and invalid states.
void main() {
  EditorState type(EditorState s, String chars) {
    var cur = s;
    for (final c in chars.split('')) {
      final (next, feedback) = EditorOps.insertChar(cur, c);
      expect(feedback, EditFeedback.ok, reason: 'insert $c');
      cur = next;
    }
    return cur;
  }

  group('insert', () {
    test('characters and symbols', () {
      var s = EditorState.empty();
      s = type(s, '2x');
      expect(debugString(s), '2x|');
      (s, _) = EditorOps.insertSymbol(s, SymbolKind.pi);
      expect(debugString(s), '2xπ|');
      (s, _) = EditorOps.insertSymbol(s, SymbolKind.factorial);
      expect(debugString(s), '2xπ!|');
    });

    test('invalid characters rejected', () {
      final s = type(EditorState.empty(), '1');
      for (final c in ['A', '(', '-', '*', '/', 'ä', '', '12']) {
        final (next, feedback) = EditorOps.insertChar(s, c);
        expect(feedback, EditFeedback.rejected, reason: 'character $c');
        expect(next, s);
      }
    });

    test('separator rules', () {
      // Leading separator allowed.
      var s = type(EditorState.empty(), '+');
      (s, _) = EditorOps.insertChar(s, ',');
      expect(debugString(s), '+,|');
      // Second separator (also mixed) rejected.
      for (final c in ['.', ',']) {
        final (next, feedback) = EditorOps.insertChar(s, c);
        expect(feedback, EditFeedback.rejected, reason: 'separator $c');
        expect(next, s);
      }
      // A new number after an operator.
      s = type(s, '5+');
      (s, _) = EditorOps.insertChar(s, '.');
      expect(debugString(s), '+,5+.|');
    });

    test('a separator to the right of the cursor counts as well', () {
      // `1|.5` or `|1.5`: no second separator (otherwise `1,.5`).
      var s = type(EditorState.empty(), '1.5');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), '1|.5');
      for (final c in ['.', ',']) {
        final (next, feedback) = EditorOps.insertChar(s, c);
        expect(feedback, EditFeedback.rejected, reason: 'separator $c');
        expect(next, s);
      }
      (s, _) = EditorOps.moveLeft(s);
      expect(EditorOps.insertChar(s, ',').$2, EditFeedback.rejected);
      // A new number starts after an operator.
      s = type(EditorState.empty(), '1+.5');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), '1|+.5');
      expect(EditorOps.insertChar(s, ',').$2, EditFeedback.ok);
    });

    test('root with index', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertRoot(s, withIndex: true);
      expect(debugString(s), r'\sqrt[|]{□}');
      s = type(s, '3');
      (s, _) = EditorOps.moveRight(s);
      s = type(s, 'x');
      expect(debugString(s), r'\sqrt[3]{x|}');
    });

    test('absolute value', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertAbs(s);
      expect(debugString(s), r'\abs{|}');
      s = type(s, 'x');
      expect(debugString(s), r'\abs{x|}');
    });

    test('functions and validation', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertFunc(s, const BuiltinRef('nCr'));
      expect(debugString(s), r'\nCr(|;□)');
      // Structural and unknown IDs rejected.
      for (final id in ['sqrt', 'root', 'nosuchfn', 'user:', 'user:xy']) {
        final (next, feedback) = EditorOps.insertFunc(s, FunctionRef.parse(id));
        expect(feedback, EditFeedback.rejected, reason: 'function $id');
        expect(next, s);
      }
      // User function and log_base.
      (s, _) = EditorOps.insertFunc(
        EditorState.empty(),
        const UserFunctionRef('f'),
      );
      expect(debugString(s), r'\f(|)');
      (s, _) = EditorOps.insertFunc(
        EditorState.empty(),
        const BuiltinRef('log_base'),
      );
      expect(debugString(s), r'\log_base_{|}(□)');
      // Zero-argument function: cursor behind it.
      (s, _) = EditorOps.insertFunc(
        EditorState.empty(),
        const BuiltinRef('rand'),
      );
      expect(debugString(s), r'\rand()|');
    });

    test('scientific', () {
      var s = type(EditorState.empty(), '15');
      (s, _) = EditorOps.insertSciExp(s);
      expect(debugString(s), '15×10^{|}');
      // Rejected without a number in front.
      for (final start in [
        EditorState.empty(),
        type(EditorState.empty(), 'x'),
        type(EditorState.empty(), '+'),
      ]) {
        final (next, feedback) = EditorOps.insertSciExp(start);
        expect(feedback, EditFeedback.rejected);
        expect(next, start);
      }
    });

    test('power variants', () {
      // Prefilled, cursor after it.
      var s = type(EditorState.empty(), 'x');
      (s, _) = EditorOps.insertPower(
        s,
        exponent: const MathRow([CharNode('2')]),
        cursorInside: false,
      );
      expect(debugString(s), r'x^{2}|');
      // After an operator: placeholder base.
      s = type(EditorState.empty(), '+');
      (s, _) = EditorOps.insertPower(s);
      expect(debugString(s), r'+\paren{|}^{□}');
      // x⁻¹-Form.
      s = type(EditorState.empty(), 'x');
      (s, _) = EditorOps.insertPower(
        s,
        exponent: const MathRow([CharNode('−'), CharNode('1')]),
        cursorInside: false,
      );
      expect(debugString(s), r'x^{−1}|');
    });

    test('value chip', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertValueChip(
        s,
        RationalValue(BigInt.from(2), BigInt.from(3)),
        sourceId: 'h1',
      );
      expect(debugString(s), '⟦2/3⟧|');
      expect((s.root[0] as ValueChipNode).sourceHistoryId, 'h1');
    });

    test('insert a row', () {
      var s = type(EditorState.empty(), 'ac');
      (s, _) = EditorOps.setCursor(s, Cursor(EditorPath(), 1));
      (s, _) = EditorOps.insertRow(s, const MathRow([CharNode('b')]));
      expect(debugString(s), 'ab|c');
      // Empty row without a mark: unchanged.
      final (same, feedback) = EditorOps.insertRow(s, const MathRow());
      expect(feedback, EditFeedback.rejected);
      expect(same, s);
    });

    test('clear', () {
      final s = type(EditorState.empty(), '1+2');
      final (next, feedback) = EditorOps.clear(s);
      expect(feedback, EditFeedback.ok);
      expect(debugString(next), '|');
      final (same, feedback2) = EditorOps.clear(next);
      expect(feedback2, EditFeedback.rejected);
      expect(same, next);
    });
  });

  group('closing a parenthesis', () {
    test(
      'all closes up to the outermost parenthesis before following text',
      () {
        const row = MathRow([
          ParenNode(
            content: MathRow([
              FuncNode(
                function: BuiltinRef('sin'),
                args: [
                  MathRow([
                    ParenNode(content: MathRow([CharNode('2')])),
                  ]),
                ],
              ),
            ]),
          ),
          CharNode('+'),
          CharNode('7'),
        ]);
        final state = EditorState(
          root: row,
          cursor: Cursor(
            EditorPath([
              const PathStep(0, 0),
              const PathStep(0, 0),
              const PathStep(0, 0),
            ]),
            1,
          ),
        );
        final (next, feedback) = EditorOps.closeParen(state, all: true);
        expect(feedback, EditFeedback.ok);
        expect(next.root, state.root);
        expect(next.cursor, Cursor(EditorPath(), 1));
        final (inserted, _) = EditorOps.insertChar(next, '×');
        expect(inserted.root.nodes[1], const CharNode('×'));
        expect(inserted.root.nodes.last, const CharNode('7'));
      },
    );

    test(
      'all stays in the enclosing fraction and rejects without a parenthesis',
      () {
        var state = EditorState.empty();
        (state, _) = EditorOps.insertFraction(state);
        (state, _) = EditorOps.insertParen(state);
        (state, _) = EditorOps.insertParen(state);
        state = type(state, '2');
        final (next, feedback) = EditorOps.closeParen(state, all: true);
        expect(feedback, EditFeedback.ok);
        expect(next.cursor.row.steps, [const PathStep(0, 0)]);
        expect(next.cursor.index, 1);
        final (unchanged, rejected) = EditorOps.closeParen(next, all: true);
        expect(rejected, EditFeedback.rejected);
        expect(unchanged, next);
      },
    );

    test('leaves the innermost Paren', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertParen(s);
      s = type(s, '1');
      (s, _) = EditorOps.insertParen(s);
      s = type(s, '2');
      expect(debugString(s), r'\paren{1\paren{2|}}');
      (s, _) = EditorOps.closeParen(s);
      expect(debugString(s), r'\paren{1\paren{2}|}');
      (s, _) = EditorOps.closeParen(s);
      expect(debugString(s), r'\paren{1\paren{2}}|');
    });

    test('jumps over structures out of the parenthesis', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertParen(s);
      (s, _) = EditorOps.insertFraction(s);
      s = type(s, '1');
      (s, _) = EditorOps.moveRight(s);
      s = type(s, '2');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'\paren{\frac{1|}{2}}');
      (s, _) = EditorOps.closeParen(s);
      expect(debugString(s), r'\paren{\frac{1}{2}}|');
    });

    test('also closes function calls (sin(30)+…)', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertFunc(s, const BuiltinRef('sin'));
      s = type(s, '30');
      (s, _) = EditorOps.closeParen(s);
      s = type(s, '+1');
      expect(debugString(s), r'\sin(30)+1|');
    });

    test('only leaves the innermost call', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertFunc(s, const BuiltinRef('sin'));
      (s, _) = EditorOps.insertFunc(s, const BuiltinRef('cos'));
      s = type(s, '1');
      (s, _) = EditorOps.closeParen(s);
      expect(debugString(s), r'\sin(\cos(1)|)');
    });

    test('no effect without a parenthesis', () {
      final s = type(EditorState.empty(), '1+2');
      final (next, feedback) = EditorOps.closeParen(s);
      expect(feedback, EditFeedback.rejected);
      expect(next, s);
    });
  });

  group('navigation', () {
    test('enters and leaves structures symmetrically', () {
      var s = EditorState(
        root: MathRow([
          const CharNode('a'),
          FractionNode(numerator: MathRow([CharNode('2')])),
        ]),
        cursor: Cursor(EditorPath([const PathStep(1, 0)]), 1),
      );
      expect(debugString(s), r'a\frac{2|}{□}');
      // Right: start of the denominator, then behind it.
      (s, _) = EditorOps.moveRight(s);
      expect(debugString(s), r'a\frac{2}{|}');
      (s, _) = EditorOps.moveRight(s);
      expect(debugString(s), r'a\frac{2}{□}|');
      // Back is the exact inverse.
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'a\frac{2}{|}');
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'a\frac{2|}{□}');
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'a\frac{|2}{□}');
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'a|\frac{2}{□}');
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'|a\frac{2}{□}');
      // Cannot go further left.
      final (same, feedback) = EditorOps.moveLeft(s);
      expect(feedback, EditFeedback.rejected);
      expect(same, s);
    });

    test('root order: index before radicand', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertRoot(s, withIndex: true);
      s = type(s, '3');
      (s, _) = EditorOps.moveRight(s);
      (s, _) = EditorOps.moveRight(s);
      expect(debugString(s), r'\sqrt[3]{□}|');
    });

    test('setting the cursor with validation', () {
      final s = type(EditorState.empty(), '12');
      final (moved, feedback) = EditorOps.setCursor(s, Cursor(EditorPath(), 1));
      expect(feedback, EditFeedback.ok);
      expect(debugString(moved), '1|2');
      for (final bad in [
        Cursor(EditorPath(), -1),
        Cursor(EditorPath(), 3),
        Cursor(EditorPath([const PathStep(0, 0)]), 0),
        Cursor(EditorPath([const PathStep(5, 0)]), 0),
      ]) {
        final (next, fb) = EditorOps.setCursor(s, bad);
        expect(fb, EditFeedback.rejected, reason: '$bad');
        expect(next, s);
      }
    });
  });

  group('delete', () {
    test('simple nodes and chips', () {
      var s = type(EditorState.empty(), '12');
      (s, _) = EditorOps.insertValueChip(s, RationalValue.fromInt(3));
      expect(debugString(s), '12⟦3⟧|');
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), '12|');
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), '1|');
    });

    test('no effect at the start of the root row', () {
      final s = EditorState.empty();
      final (next, feedback) = EditorOps.backspace(s);
      expect(feedback, EditFeedback.rejected);
      expect(next, s);
    });

    test('dissolving a power', () {
      var s = type(EditorState.empty(), 'x');
      (s, _) = EditorOps.insertPower(s);
      s = type(s, '2');
      (s, _) = EditorOps.setCursor(
        s,
        Cursor(EditorPath([const PathStep(1, 0)]), 0),
      );
      expect(debugString(s), r'x^{|2}');
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), 'x|2');
      // Empty exponent: the Sup disappears.
      (s, _) = EditorOps.insertPower(s);
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), 'x|2');
    });

    test('dissolving parenthesis and absolute value', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertParen(s);
      s = type(s, 'a');
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'\paren{|a}');
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), '|a');
    });

    test('marking a root with a full radicand', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertRoot(s, withIndex: true);
      s = type(s, '3');
      (s, _) = EditorOps.moveRight(s);
      s = type(s, 'x');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'\sqrt[|3]{x}');
      (s, _) = EditorOps.backspace(s);
      expect(s.markedStructure, isNotNull);
      expect(debugString(s), '【${r'\sqrt[|3]{x}'}】');
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), '|');
    });

    test('dissolving and marking a multi-argument nCr', () {
      var s = EditorState.empty();
      (s, _) = EditorOps.insertFunc(s, const BuiltinRef('nCr'));
      s = type(s, '5');
      // Second argument empty → dissolve.
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'\nCr(|5;□)');
      (s, _) = EditorOps.backspace(s);
      expect(debugString(s), '|5');
      // Second argument full → mark.
      (s, _) = EditorOps.insertFunc(s, const BuiltinRef('nCr'));
      s = type(s, '5');
      (s, _) = EditorOps.moveRight(s);
      s = type(s, '2');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      expect(debugString(s), r'\nCr(|5;2)5');
      (s, _) = EditorOps.backspace(s);
      expect(s.markedStructure, isNotNull);
    });

    test('any input clears the mark', () {
      var s = type(EditorState.empty(), '1');
      (s, _) = EditorOps.insertFraction(s);
      s = type(s, '2');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.backspace(s);
      expect(s.markedStructure, isNotNull);
      (s, _) = EditorOps.insertChar(s, '9');
      expect(s.markedStructure, isNull);
      expect(debugString(s), r'\frac{9|1}{2}');
    });

    test('navigation clears the mark', () {
      var s = type(EditorState.empty(), '1');
      (s, _) = EditorOps.insertFraction(s);
      s = type(s, '2');
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.moveLeft(s);
      (s, _) = EditorOps.backspace(s);
      expect(s.markedStructure, isNotNull);
      (s, _) = EditorOps.moveRight(s);
      expect(s.markedStructure, isNull);
    });
  });

  group('invalid states', () {
    EditorState dangling() => EditorState(
      root: const MathRow([CharNode('1')]),
      cursor: Cursor(EditorPath([const PathStep(3, 0)]), 0),
    );

    EditorState badIndex() => EditorState(
      root: const MathRow([CharNode('1')]),
      cursor: Cursor(EditorPath(), 7),
    );

    test('all ops reject a dangling cursor', () {
      final s = dangling();
      expect(EditorOps.insertChar(s, '2').$2, EditFeedback.rejected);
      expect(
        EditorOps.insertSymbol(s, SymbolKind.pi).$2,
        EditFeedback.rejected,
      );
      expect(EditorOps.insertFraction(s).$2, EditFeedback.rejected);
      expect(EditorOps.insertPower(s).$2, EditFeedback.rejected);
      expect(EditorOps.insertRoot(s).$2, EditFeedback.rejected);
      expect(EditorOps.insertParen(s).$2, EditFeedback.rejected);
      expect(EditorOps.insertAbs(s).$2, EditFeedback.rejected);
      expect(
        EditorOps.insertFunc(s, const BuiltinRef('sin')).$2,
        EditFeedback.rejected,
      );
      expect(EditorOps.insertSciExp(s).$2, EditFeedback.rejected);
      expect(
        EditorOps.insertValueChip(s, RationalValue.fromInt(1)).$2,
        EditFeedback.rejected,
      );
      expect(
        EditorOps.insertRow(s, const MathRow([CharNode('2')])).$2,
        EditFeedback.rejected,
      );
      expect(EditorOps.backspace(s).$2, EditFeedback.rejected);
      expect(EditorOps.moveLeft(s).$2, EditFeedback.rejected);
      expect(EditorOps.moveRight(s).$2, EditFeedback.rejected);
      expect(EditorOps.closeParen(s).$2, EditFeedback.rejected);
    });

    test('all ops reject a wrong index', () {
      final s = badIndex();
      expect(EditorOps.insertChar(s, '2').$2, EditFeedback.rejected);
      expect(EditorOps.backspace(s).$2, EditFeedback.rejected);
      expect(EditorOps.moveLeft(s).$2, EditFeedback.rejected);
      expect(EditorOps.moveRight(s).$2, EditFeedback.rejected);
      expect(EditorOps.insertFraction(s).$2, EditFeedback.rejected);
    });

    test('a broken mark is only cleared', () {
      final rootMark = EditorState(
        root: const MathRow([CharNode('1')]),
        cursor: Cursor(EditorPath(), 1),
        markedStructure: EditorPath(),
      );
      final (next, feedback) = EditorOps.backspace(rootMark);
      expect(feedback, EditFeedback.ok);
      expect(next.markedStructure, isNull);

      final danglingMark = EditorState(
        root: const MathRow([CharNode('1')]),
        cursor: Cursor(EditorPath(), 1),
        markedStructure: EditorPath([const PathStep(9, 0)]),
      );
      final (next2, feedback2) = EditorOps.backspace(danglingMark);
      expect(feedback2, EditFeedback.ok);
      expect(next2.markedStructure, isNull);
    });

    test('broken slot index in navigation', () {
      final s = EditorState(
        root: const MathRow([
          FractionNode(
            numerator: MathRow([CharNode('1')]),
            denominator: MathRow(),
          ),
        ]),
        cursor: Cursor(EditorPath([const PathStep(0, 5)]), 0),
      );
      expect(EditorOps.moveLeft(s).$2, EditFeedback.rejected);
      expect(EditorOps.moveRight(s).$2, EditFeedback.rejected);
      expect(EditorOps.backspace(s).$2, EditFeedback.rejected);
    });
  });

  group('typing with conversion (6.7)', () {
    EditorState typeLetters(EditorState s, String letters) {
      var cur = s;
      for (final c in letters.split('')) {
        final (next, feedback) = EditorOps.typeLetter(cur, c);
        expect(feedback, EditFeedback.ok, reason: 'type $c');
        cur = next;
      }
      return cur;
    }

    test('function names become templates', () {
      var s = typeLetters(EditorState.empty(), 'sin');
      expect(debugString(s), r'\sin(|)');
      s = typeLetters(EditorState.empty(), 'ln');
      expect(debugString(s), r'\ln(|)');
      // Capitalization does not matter.
      s = typeLetters(EditorState.empty(), 'SIN');
      expect(debugString(s), r'\sin(|)');
      // Mixed capitalization from the registry.
      s = typeLetters(EditorState.empty(), 'ncr');
      expect(debugString(s), r'\nCr(|;□)');
    });

    test('sqrt/root become roots', () {
      var s = typeLetters(EditorState.empty(), 'sqrt');
      expect(debugString(s), r'\sqrt{|}');
      s = typeLetters(EditorState.empty(), 'root');
      expect(debugString(s), r'\sqrt[|]{□}');
    });

    test('pi/ans become symbols', () {
      var s = typeLetters(EditorState.empty(), 'pi');
      expect(debugString(s), 'π|');
      s = typeLetters(EditorState.empty(), 'ans');
      expect(debugString(s), 'ans|');
    });

    test('unknown names and single letters stay', () {
      var s = typeLetters(EditorState.empty(), 'ab');
      expect(debugString(s), 'ab|');
      s = typeLetters(EditorState.empty(), 'e');
      expect(debugString(s), 'e|');
      s = typeLetters(EditorState.empty(), 'x');
      expect(debugString(s), 'x|');
    });

    test('conversion after an operator and a number', () {
      var s = type(EditorState.empty(), '2+');
      s = typeLetters(s, 'sin');
      expect(debugString(s), r'2+\sin(|)');
      s = type(EditorState.empty(), '2');
      s = typeLetters(s, 'pi');
      expect(debugString(s), '2π|');
    });

    test('a name after other letters converts, the letters stay', () {
      final cases = <String, String>{
        'xsin': r'x\sin(|)',
        'xcos': r'x\cos(|)',
        'xln': r'x\ln(|)',
        'xsqrt': r'x\sqrt{|}',
        'xpi': 'xπ|',
        'abxtan': r'abx\tan(|)',
        // The longest name wins.
        'asin': r'\asin(|)',
        'xasin': r'x\asin(|)',
        'atan': r'\atan(|)',
      };
      for (final entry in cases.entries) {
        final s = typeLetters(EditorState.empty(), entry.key);
        expect(debugString(s), entry.value, reason: entry.key);
      }
    });

    test('hyperbolic functions can be typed', () {
      final cases = <String, String>{
        'sinh': r'\sinh(|)',
        'cosh': r'\cosh(|)',
        'tanh': r'\tanh(|)',
        'asinh': r'\asinh(|)',
        'acosh': r'\acosh(|)',
        'atanh': r'\atanh(|)',
        'xsinh': r'x\sinh(|)',
      };
      for (final entry in cases.entries) {
        final s = typeLetters(EditorState.empty(), entry.key);
        expect(debugString(s), entry.value, reason: entry.key);
      }
    });

    test('h only upgrades an empty call at its start', () {
      // Argument already started: h is a variable.
      var s = typeLetters(EditorState.empty(), 'sinxh');
      expect(debugString(s), r'\sin(xh|)');
      // Other functions have no hyperbolic variant.
      s = typeLetters(EditorState.empty(), 'lnh');
      expect(debugString(s), r'\ln(h|)');
      // A second h stays a variable.
      s = typeLetters(EditorState.empty(), 'sinhh');
      expect(debugString(s), r'\sinh(h|)');
    });

    test('invalid inputs rejected', () {
      final s = EditorState.empty();
      for (final c in ['1', '+', '(', '', 'ab', 'ä']) {
        final (next, feedback) = EditorOps.typeLetter(s, c);
        expect(feedback, EditFeedback.rejected, reason: 'type $c');
        expect(next, s);
      }
    });
  });
}
