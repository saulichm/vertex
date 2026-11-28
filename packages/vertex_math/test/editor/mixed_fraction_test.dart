import 'package:test/test.dart';
import 'package:vertex_math/src/workspace/definitions.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  MathRow chars(String text) =>
      MathRow([for (final char in text.split('')) CharNode(char)]);
  MathRow mixed(String whole, String num, String den) => MathRow([
    FractionNode(
      whole: chars(whole),
      numerator: chars(num),
      denominator: chars(den),
    ),
  ]);
  InputEvaluation run(MathRow row, {Environment? env}) => evaluateEditorInput(
    row: row,
    env: env ?? Environment.empty,
    ans: RationalValue.fromInt(0),
    angleMode: AngleMode.deg,
  );

  test('a mixed fraction is a sum and binds as one operand', () {
    for (final (whole, expected) in [('2', 7), ('−2', -7)]) {
      final row = mixed(whole, '1', '3');
      expect(
        run(row).value,
        RationalValue(BigInt.from(expected), BigInt.from(3)),
      );
      final square = MathRow([...row.nodes, SupNode(exponent: chars('2'))]);
      expect(run(square).value, RationalValue(BigInt.from(49), BigInt.from(9)));
      final linear = (toLinear(row) as Ok<String, MathError>).value;
      expect(
        run((fromLinear(linear) as Ok<MathRow, MathError>).value).value,
        run(row).value,
      );
    }
    final negated = MathRow([
      const CharNode('−'),
      ...mixed('2', '1', '3').nodes,
    ]);
    expect(run(negated).value, RationalValue(BigInt.from(-7), BigInt.from(3)));
    expect(run(mixed('2', '1', '0')).error, isA<MathError>());
    expect(run(mixed('', '1', '3')).error, isA<MathError>());
  });

  test('the template takes over the integer; all three slots are editable', () {
    final state = EditorState(
      root: chars('−2'),
      cursor: Cursor(EditorPath(), 2),
    );
    var (next, feedback) = EditorOps.insertMixedFraction(state);
    expect(feedback, EditFeedback.ok);
    expect(next.root.nodes.first, const CharNode('−'));
    final fraction = next.root.nodes.last as FractionNode;
    expect(fraction.whole, chars('2'));
    expect(next.cursor, Cursor(EditorPath([const PathStep(1, 1)]), 0));
    next = EditorOps.insertChar(next, '1').$1;
    next = EditorOps.moveRight(next).$1;
    next = EditorOps.insertChar(next, '3').$1;
    expect(
      run(next.root).value,
      RationalValue(BigInt.from(-7), BigInt.from(3)),
    );
    expect(EditorJson.stateFromJson(EditorJson.stateToJson(next)), next);
    final empty = EditorOps.insertMixedFraction(EditorState.empty()).$1;
    expect(empty.cursor, Cursor(EditorPath([const PathStep(0, 0)]), 0));
    expect((empty.root.nodes.single as FractionNode).slots.length, 3);
  });

  test('formatting keeps exact value and sign', () {
    for (final (num, expected) in [
      (7, '= 2 1/3'),
      (-7, '= −2 1/3'),
      (1, '= 1/3'),
    ]) {
      final value = RationalValue(BigInt.from(num), BigInt.from(3));
      final formatted = Formatter.format(
        value,
        const FormatSettings(),
        override: DisplayOverride.mixedFraction,
      );
      expect(formatted.toDisplayString(separator: ','), expected);
      expect(formatted.isExact, isTrue);
    }
  });

  test('y can be defined and used in calculations and function bodies', () {
    final definition = (fromLinear('y:=5') as Ok<MathRow, MathError>).value;
    expect(run(definition).error, isNull);
    expect(run(definition).value, RationalValue.fromInt(5));
    final expression = (fromLinear('y*2') as Ok<MathRow, MathError>).value;
    expect(
      run(
        expression,
        env: Environment(variables: {'y': RationalValue.fromInt(5)}),
      ).value,
      RationalValue.fromInt(10),
    );
    final row = mixed('y', '1', '3');
    expect(collectVariableRefs(row), contains('y'));
  });
}
