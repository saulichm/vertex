import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

/// Property tests of the editor model over seeded random rows, states
/// and operations: P1 JSON round trip, P2 linearization (AST preserved),
/// P3 cursor invariant, P4 insert/backspace inverse, P5 left/right
/// inverse, P6 AST stability.
///
/// Every property runs [rounds] rounds, each with its own seed derived
/// from [seed], so a run is reproducible and a failure names its round.
/// The environment variable `VERTEX_PROPERTY_ROUNDS` overrides the
/// number of rounds for a longer search.
void main() {
  const seed = 20261003;
  final rounds =
      int.tryParse(Platform.environment['VERTEX_PROPERTY_ROUNDS'] ?? '') ?? 24;

  /// Generator of round [round] of the property with number [property].
  _Gen genOf(int property, int round) =>
      _Gen(math.Random(seed + property + 7919 * round));

  /// Direct route row → tokenizer → parser (no linear names needed).
  Result<Statement, MathError> parseDirect(MathRow row) {
    final tokens = tokenizeRow(row);
    if (tokens is Err<List<Token>, MathError>) return Err(tokens.error);
    return Parser.parse((tokens as Ok<List<Token>, MathError>).value);
  }

  /// S-expression with normalized division: A.3 always maps `/` to a
  /// [FractionNode], so structural (`/`) vs. explicit (`÷`) mean the same
  /// and are unified.
  String normSexpr(Statement s) => toSExpr(s).replaceAll('(/ ', '(÷ ');

  /// Chips in [row] (transitive).
  List<ValueChipNode> chipsOf(MathRow row) => [
    for (final node in row.nodes) ...[
      if (node is ValueChipNode) node,
      for (final slot in node.slots) ...chipsOf(slot),
    ],
  ];

  /// Like [normSexpr], but every chip of the direct route (`chip(v)`) is
  /// replaced by the S-expression of its linear text (the way back knows
  /// no chips, only their numbers).
  String normDirect(Statement s, MathRow row) {
    var text = normSexpr(s);
    for (final chip in chipsOf(row)) {
      final lin = (toLinear(MathRow([chip])) as Ok<String, MathError>).value;
      final back = (fromLinear(lin) as Ok<MathRow, MathError>).value;
      final stmt = (parseDirect(back) as Ok<Statement, MathError>).value;
      text = text.replaceAll('chip(${chip.value})', normSexpr(stmt));
    }
    return text;
  }

  /// Error class for P2: [IncompleteExpression] and [UnexpectedToken]
  /// only differ in the terminator context (end of slot vs. `)`/`,` in
  /// flat text) and count as equal.
  String errClass(MathError e) => switch (e) {
    IncompleteExpression() || UnexpectedToken() => 'syntax',
    _ => e.runtimeType.toString(),
  };

  /// `true` for an empty slot anywhere in [row] (transitive).
  bool hasEmptySlot(MathRow row) {
    for (final node in row.nodes) {
      for (final slot in node.slots) {
        if (slot.isEmpty) return true;
        if (hasEmptySlot(slot)) return true;
      }
    }
    return false;
  }

  /// Function names used in [row] (transitive) for fromLinear.
  Set<String> userFns(MathRow row) {
    final names = <String>{};
    void visit(MathRow r) {
      for (final node in r.nodes) {
        if (node case FuncNode(function: UserFunctionRef(:final name))) {
          names.add(name);
        }
        for (final slot in node.slots) {
          visit(slot);
        }
      }
    }

    visit(row);
    return names;
  }

  group('editor properties', () {
    test('P1 JSON round trip', () {
      for (var round = 0; round < rounds; round++) {
        final gen = genOf(0, round);
        for (var k = 0; k < 300; k++) {
          final row = gen.row(depth: 3);
          final json = EditorJson.rowToJson(row);
          expect(
            EditorJson.rowFromJson(jsonDecode(jsonEncode(json))),
            row,
            reason: 'round $round row $k',
          );
          final state = gen.state(row);
          final stateJson = EditorJson.stateToJson(state);
          expect(
            EditorJson.stateFromJson(jsonDecode(jsonEncode(stateJson))),
            state,
            reason: 'round $round state $k',
          );
        }
      }
    });

    test('P2 linearization preserves meaning', () {
      for (var round = 0; round < rounds; round++) {
        final gen = genOf(1, round);
        var okBoth = 0;
        var errBoth = 0;
        for (var k = 0; k < 500; k++) {
          final row = gen.row(depth: 3);
          final direct = parseDirect(row);
          final linear = toLinear(row, userFunctions: userFns(row));
          // With empty slots the honest first errors may differ
          // (different traversal order); otherwise the error type
          // must match.
          final strict = !hasEmptySlot(row);
          void expectSameErr(
            Result<Statement, MathError> a,
            MathError b,
            String where,
          ) {
            expect(a.isErr, isTrue, reason: where);
            if (strict) {
              expect(
                errClass((a as Err<Statement, MathError>).error),
                errClass(b),
                reason: where,
              );
            }
          }

          if (linear is Err<String, MathError>) {
            expectSameErr(direct, linear.error, 'round $round row $k');
            errBoth++;
            continue;
          }
          final text = (linear as Ok<String, MathError>).value;
          final back = fromLinear(text, userFunctions: userFns(row));
          if (back is Err<MathRow, MathError>) {
            expectSameErr(
              direct,
              back.error,
              'round $round row $k `$text` back ${back.error}',
            );
            errBoth++;
            continue;
          }
          final again = parseDirect((back as Ok<MathRow, MathError>).value);
          if (direct is Ok<Statement, MathError> &&
              again is Ok<Statement, MathError>) {
            expect(
              normSexpr(again.value),
              normDirect(direct.value, row),
              reason: 'round $round row $k `$text`',
            );
            okBoth++;
          } else {
            expect(
              direct.isErr && again.isErr,
              isTrue,
              reason: 'round $round row $k `$text` success on one side only',
            );
            if (strict) {
              expect(
                errClass((direct as Err<Statement, MathError>).error),
                errClass((again as Err<Statement, MathError>).error),
                reason: 'round $round row $k `$text`',
              );
            }
            errBoth++;
          }
        }
        // Both sides occurred (otherwise the property would be hollow).
        expect(okBoth, greaterThan(50), reason: 'ok $okBoth, err $errBoth');
        expect(errBoth, greaterThan(50), reason: 'ok $okBoth, err $errBoth');
      }
    });

    test('P3 cursor stays valid', () {
      // The most expensive property: a quarter of the rounds.
      for (var round = 0; round < (rounds + 3) ~/ 4; round++) {
        final gen = genOf(2, round);
        for (var trial = 0; trial < 60; trial++) {
          var s = EditorState.empty();
          for (var step = 0; step < 80; step++) {
            final (next, feedback) = gen.randomOp(s);
            _assertValid(next, 'round $round t$trial s$step');
            // `rejected` exactly when the state has not changed.
            if ((feedback == EditFeedback.rejected) != (next == s)) {
              fail(
                'round $round t$trial s$step $feedback: '
                '${debugString(s)} → ${debugString(next)}',
              );
            }
            // Every reachable state serializes, linearizes and tokenizes
            // without throwing.
            expect(
              EditorJson.stateFromJson(
                jsonDecode(jsonEncode(EditorJson.stateToJson(next))),
              ),
              next,
            );
            toLinear(next.root);
            tokenizeRow(next.root);
            toSpeech(next.root);
            s = next;
          }
        }
      }
    });

    test('P4 backspace undoes insert', () {
      for (var round = 0; round < rounds; round++) {
        final gen = genOf(3, round);
        var checked = 0;
        for (var trial = 0; trial < 300; trial++) {
          final s = gen.calmeState();
          final c = gen.insertChar();
          final (ins, fb) = EditorOps.insertChar(s, c);
          if (fb == EditFeedback.rejected) continue;
          final (back, fbBack) = EditorOps.backspace(ins);
          expect(fbBack, EditFeedback.ok);
          expect(
            back,
            s,
            reason: 'round $round character $c at ${debugString(s)}',
          );
          checked++;
        }
        expect(checked, greaterThan(200));
      }
    });

    test('P5 left/right are inverse', () {
      for (var round = 0; round < rounds; round++) {
        final gen = genOf(4, round);
        var checked = 0;
        for (var trial = 0; trial < 300; trial++) {
          final s = gen.calmeState();
          final (r, fbr) = EditorOps.moveRight(s);
          if (fbr == EditFeedback.ok) {
            final (l, _) = EditorOps.moveLeft(r);
            expect(l, s, reason: 'round $round right/left ${debugString(s)}');
            checked++;
          }
          final (l, fbl) = EditorOps.moveLeft(s);
          if (fbl == EditFeedback.ok) {
            final (r2, _) = EditorOps.moveRight(l);
            expect(r2, s, reason: 'round $round left/right ${debugString(s)}');
            checked++;
          }
        }
        expect(checked, greaterThan(200));
      }
    });

    test('P6 AST–row round trip is stable', () {
      for (var round = 0; round < rounds; round++) {
        final gen = genOf(5, round);
        var checked = 0;
        for (var k = 0; k < 500; k++) {
          final row = gen.row(depth: 3);
          final direct = parseDirect(row);
          if (direct is Err<Statement, MathError>) continue;
          final row2 = rowOfStatement(
            (direct as Ok<Statement, MathError>).value,
          );
          final again = parseDirect(row2);
          expect(
            again.isErr,
            isFalse,
            reason:
                'round $round row $k cannot be parsed again: ${debugString(EditorState(root: row2, cursor: Cursor(EditorPath(), 0)))}',
          );
          expect(
            normSexpr((again as Ok<Statement, MathError>).value),
            normSexpr(direct.value),
            reason: 'round $round row $k',
          );
          checked++;
        }
        expect(checked, greaterThan(50));
      }
    });
  });
}

/// Checks the cursor and mark invariant of [s].
void _assertValid(EditorState s, String where) {
  MathRow? at(MathRow root, EditorPath path) {
    var row = root;
    for (final step in path.steps) {
      if (step.nodeIndex < 0 || step.nodeIndex >= row.length) return null;
      final slots = row[step.nodeIndex].slots;
      if (step.slotIndex < 0 || step.slotIndex >= slots.length) return null;
      row = slots[step.slotIndex];
    }
    return row;
  }

  final row = at(s.root, s.cursor.row);
  expect(row, isNotNull, reason: '$where cursor path');
  expect(
    s.cursor.index >= 0 && s.cursor.index <= row!.length,
    isTrue,
    reason: '$where cursor index',
  );
  final mark = s.markedStructure;
  if (mark != null) {
    expect(mark.isRoot, isFalse, reason: '$where mark at root');
    final parent = at(
      s.root,
      EditorPath(mark.steps.sublist(0, mark.steps.length - 1)),
    );
    expect(parent, isNotNull, reason: '$where mark path');
    if (parent == null) return;
    final nodeIndex = mark.steps.last.nodeIndex;
    expect(
      nodeIndex >= 0 && nodeIndex < parent.length,
      isTrue,
      reason: '$where marked node',
    );
    if (nodeIndex < 0 || nodeIndex >= parent.length) return;
    expect(
      parent[nodeIndex].slots.isNotEmpty,
      isTrue,
      reason: '$where marked structure',
    );
  }
}

/// Random generator for rows, states and operations (seed from outside).
class _Gen {
  _Gen(this.random);

  final math.Random random;

  static const _digits = '0123456789';
  static const _letters = 'abcdefoxy';
  static const _ops = ['+', '−', '×', '÷'];
  static const _funcNames = ['f', 'g', 'h'];

  String insertChar() {
    final r = random.nextInt(20);
    if (r < 10) return _digits[random.nextInt(10)];
    if (r < 12) return random.nextBool() ? '.' : ',';
    if (r < 16) return _ops[random.nextInt(4)];
    return _letters[random.nextInt(_letters.length)];
  }

  Value _value() {
    final r = random.nextInt(4);
    if (r == 0) return RationalValue.fromInt(random.nextInt(21) - 10);
    if (r == 1) {
      return RationalValue(
        BigInt.from(random.nextInt(21) - 10),
        BigInt.from(random.nextInt(9) + 1),
      );
    }
    return RealValue((random.nextDouble() - 0.5) * 20);
  }

  MathRow row({required int depth, bool chips = true}) {
    final len = random.nextInt(5);
    return MathRow([
      for (var k = 0; k < len; k++)
        node(depth: depth, chips: chips, topLevel: true),
    ]);
  }

  MathNode node({
    required int depth,
    required bool chips,
    required bool topLevel,
  }) {
    final r = random.nextInt(depth <= 0 ? 60 : 100);
    if (r < 25) return CharNode(_digits[random.nextInt(10)]);
    if (r < 30) return CharNode(random.nextBool() ? '.' : ',');
    if (r < 40) return CharNode(_ops[random.nextInt(4)]);
    if (r < 48) return CharNode(_letters[random.nextInt(_letters.length)]);
    if (r < 54) {
      var kind = SymbolKind.values[random.nextInt(7)];
      // No ≔ in slots (otherwise almost only error cases).
      if (!topLevel && kind == SymbolKind.assign) kind = SymbolKind.pi;
      return SymbolNode(kind);
    }
    if (r < 60) {
      if (!chips) return CharNode(_digits[random.nextInt(10)]);
      return ValueChipNode(value: _value());
    }
    if (depth <= 0) return CharNode(_digits[random.nextInt(10)]);
    MathRow sub() => row(depth: depth - 1, chips: chips);
    switch (random.nextInt(9)) {
      case 0:
        return FractionNode(numerator: sub(), denominator: sub());
      case 7:
        return FractionNode(whole: sub(), numerator: sub(), denominator: sub());
      case 1:
        return SupNode(exponent: sub());
      case 2:
        return random.nextBool()
            ? RootNode(radicand: sub())
            : RootNode(index: sub(), radicand: sub());
      case 3:
        return ParenNode(content: sub());
      case 4:
        return AbsNode(content: sub());
      case 5:
        return _funcNode(sub);
      case 6:
        return SciExpNode(exponent: sub());
      default:
        return FractionNode(numerator: sub(), denominator: sub());
    }
  }

  MathNode _funcNode(MathRow Function() sub) {
    switch (random.nextInt(6)) {
      case 0:
        return FuncNode(function: const BuiltinRef('sin'), args: [sub()]);
      case 1:
        return FuncNode(
          function: const BuiltinRef('nCr'),
          args: [sub(), sub()],
        );
      case 2:
        return FuncNode(
          function: const BuiltinRef('log_base'),
          base: sub(),
          args: [sub()],
        );
      case 3:
        return const FuncNode(function: BuiltinRef('rand'));
      case 4:
        return FuncNode(
          function: UserFunctionRef(_funcNames[random.nextInt(3)]),
          args: [sub()],
        );
      default:
        return FuncNode(
          function: const BuiltinRef('min'),
          args: [sub(), sub()],
        );
    }
  }

  /// Random state with a valid cursor, without a mark.
  EditorState calmeState() {
    var s = EditorState.empty();
    final steps = 5 + random.nextInt(20);
    for (var k = 0; k < steps; k++) {
      final r = random.nextInt(10);
      if (r < 5) {
        s = EditorOps.insertChar(s, insertChar()).$1;
      } else if (r < 6) {
        s = EditorOps.insertSymbol(s, SymbolKind.values[random.nextInt(7)]).$1;
      } else if (r < 7) {
        s = EditorOps.insertFraction(s).$1;
      } else if (r < 8) {
        s = EditorOps.insertPower(s).$1;
      } else if (r < 9) {
        s = random.nextBool()
            ? EditorOps.moveLeft(s).$1
            : EditorOps.moveRight(s).$1;
      } else {
        s = EditorOps.insertParen(s).$1;
      }
    }
    return s;
  }

  /// Random state with a valid cursor and possibly a mark.
  EditorState state(MathRow row) {
    final spots = _spots(row);
    final (path, index) = spots[random.nextInt(spots.length)];
    EditorPath? mark;
    if (random.nextBool() && spots.length > 1) {
      final candidate = spots[random.nextInt(spots.length)].$1;
      if (!candidate.isRoot) mark = candidate;
    }
    return EditorState(
      root: row,
      cursor: Cursor(path, index),
      markedStructure: mark,
    );
  }

  /// Applies a random operation and returns its result with feedback.
  (EditorState, EditFeedback) randomOp(EditorState s) {
    switch (random.nextInt(24)) {
      case 0:
        return EditorOps.insertChar(s, insertChar());
      case 1:
        return EditorOps.insertSymbol(s, SymbolKind.values[random.nextInt(7)]);
      case 2:
        return EditorOps.insertFraction(s);
      case 3:
        return random.nextBool()
            ? EditorOps.insertPower(s)
            : EditorOps.insertPower(
                s,
                exponent: row(depth: 1),
                cursorInside: false,
              );
      case 4:
        return EditorOps.insertRoot(s, withIndex: random.nextBool());
      case 5:
        return EditorOps.insertParen(s);
      case 6:
        return EditorOps.closeParen(s, all: random.nextInt(4) == 0);
      case 7:
        return EditorOps.insertAbs(s);
      case 8:
        const functions = <FunctionRef>[
          BuiltinRef('sin'),
          BuiltinRef('nCr'),
          BuiltinRef('log_base'),
          BuiltinRef('rand'),
          UserFunctionRef('f'),
          BuiltinRef('min'),
        ];
        return EditorOps.insertFunc(
          s,
          functions[random.nextInt(functions.length)],
        );
      case 9:
        return EditorOps.insertSciExp(s);
      case 10:
        return EditorOps.insertValueChip(s, _value());
      case 11:
        return EditorOps.insertRow(s, row(depth: 1));
      case 12 || 13:
        return EditorOps.backspace(s);
      case 14:
        return EditorOps.moveLeft(s);
      case 15:
        return EditorOps.moveRight(s);
      case 16:
        return EditorOps.toggleSign(s);
      case 17:
        return EditorOps.insertMixedFraction(s);
      case 18:
        const radixes = [2, 8, 10, 16];
        return EditorOps.insertBaseDigit(
          s,
          '0123456789abcdef'[random.nextInt(16)],
          radixes[random.nextInt(4)],
        );
      case 19:
        const radixes = [2, 8, 10, 16];
        return EditorOps.backspaceLiteral(s, radix: radixes[random.nextInt(4)]);
      case 20 || 21:
        return EditorOps.typeLetter(s, 'sincotaplqrh'[random.nextInt(12)]);
      case 22:
        final spots = _spots(s.root);
        final (path, index) = spots[random.nextInt(spots.length)];
        return EditorOps.setCursor(s, Cursor(path, index));
      default:
        // Rarely, so that long sequences build up.
        return random.nextInt(6) == 0
            ? EditorOps.clear(s)
            : (s, EditFeedback.rejected);
    }
  }

  /// All valid cursor positions in [row] (transitive).
  List<(EditorPath, int)> _spots(MathRow row) {
    final spots = <(EditorPath, int)>[];
    void visit(MathRow r, EditorPath p) {
      for (var i = 0; i <= r.length; i++) {
        spots.add((p, i));
      }
      for (var i = 0; i < r.length; i++) {
        final slots = r[i].slots;
        for (var j = 0; j < slots.length; j++) {
          visit(slots[j], p.child(PathStep(i, j)));
        }
      }
    }

    visit(row, EditorPath());
    return spots;
  }
}
