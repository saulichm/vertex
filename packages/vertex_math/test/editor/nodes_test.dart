import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// Node equality, slot order and [Slots.withSlot].
void main() {
  MathRow chars(String s) =>
      MathRow([for (final c in s.split('')) CharNode(c)]);

  group('equality', () {
    test('rows and leaves', () {
      expect(chars('12'), chars('12'));
      expect(chars('12').hashCode, chars('12').hashCode);
      expect(chars('12'), isNot(chars('13')));
      expect(const MathRow(), const MathRow());
      expect(const CharNode('x'), isNot(const SymbolNode(SymbolKind.pi)));
      for (final kind in SymbolKind.values) {
        expect(SymbolNode(kind), SymbolNode(kind));
        expect(SymbolNode(kind).hashCode, isA<int>());
        expect(SymbolNode(kind).toString(), contains('SymbolNode'));
      }
      expect(chars('1').toString(), contains('MathRow'));
      expect(const CharNode('1').toString(), contains("CharNode('1')"));
    });

    test('structures', () {
      expect(
        FractionNode(numerator: chars('1'), denominator: chars('2')),
        FractionNode(numerator: chars('1'), denominator: chars('2')),
      );
      expect(
        FractionNode(numerator: chars('1')),
        isNot(FractionNode(denominator: chars('1'))),
      );
      expect(
        const SupNode(exponent: MathRow([CharNode('2')])),
        const SupNode(exponent: MathRow([CharNode('2')])),
      );
      expect(const SupNode(), isNot(const SciExpNode()));
      expect(
        RootNode(index: chars('3'), radicand: chars('x')),
        RootNode(index: chars('3'), radicand: chars('x')),
      );
      expect(const RootNode(), isNot(RootNode(index: chars('3'))));
      expect(ParenNode(content: chars('1')), ParenNode(content: chars('1')));
      expect(
        ParenNode(content: chars('1')),
        isNot(AbsNode(content: chars('1'))),
      );
      expect(
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
      );
      expect(
        FuncNode(function: const BuiltinRef('sin'), args: [chars('x')]),
        isNot(FuncNode(function: const BuiltinRef('cos'), args: [chars('x')])),
      );
      expect(
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('2'),
          args: [chars('x')],
        ),
        isNot(
          FuncNode(function: const BuiltinRef('log_base'), args: [chars('x')]),
        ),
      );
      expect(
        ValueChipNode(value: RationalValue.fromInt(1)),
        ValueChipNode(value: RationalValue.fromInt(1)),
      );
      expect(
        ValueChipNode(value: RationalValue.fromInt(1)),
        isNot(
          ValueChipNode(value: RationalValue.fromInt(1), sourceHistoryId: 'h'),
        ),
      );
      for (final node in [
        FractionNode(numerator: chars('1')),
        const SupNode(),
        const RootNode(),
        const ParenNode(),
        const AbsNode(),
        const FuncNode(function: BuiltinRef('sin')),
        const SciExpNode(),
        ValueChipNode(value: RationalValue.fromInt(0)),
      ]) {
        expect(node.hashCode, isA<int>());
        expect(node.toString(), isNotEmpty);
      }
    });

    test('state and feedback', () {
      expect(EditorState.empty(), EditorState.empty());
      expect(EditorState.empty().hashCode, isA<int>());
      expect(EditorState.empty().toString(), contains('EditorState'));
      expect(
        EditorState.empty(),
        isNot(
          EditorState(
            root: const MathRow(),
            cursor: Cursor(EditorPath(), 0),
            markedStructure: EditorPath([const PathStep(0, 0)]),
          ),
        ),
      );
      expect(EditFeedback.values, [EditFeedback.ok, EditFeedback.rejected]);
    });
  });

  group('slots', () {
    test('order per node', () {
      final num = chars('1');
      final den = chars('2');
      expect(FractionNode(numerator: num, denominator: den).slots, [num, den]);
      expect(SupNode(exponent: num).slots, [num]);
      expect(RootNode(index: num, radicand: den).slots, [num, den]);
      expect(RootNode(radicand: num).slots, [num]);
      expect(ParenNode(content: num).slots, [num]);
      expect(AbsNode(content: num).slots, [num]);
      expect(
        FuncNode(function: const BuiltinRef('nCr'), args: [num, den]).slots,
        [num, den],
      );
      expect(
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: num,
          args: [den],
        ).slots,
        [num, den],
      );
      expect(const FuncNode(function: BuiltinRef('rand')).slots, isEmpty);
      expect(SciExpNode(exponent: num).slots, [num]);
      for (final leaf in [
        const CharNode('1'),
        const SymbolNode(SymbolKind.pi),
        ValueChipNode(value: RationalValue.fromInt(1)),
      ]) {
        expect(leaf.slots, isEmpty);
      }
    });

    test('withSlot replaces exactly one slot', () {
      final into = chars('9');
      expect(
        FractionNode(
          numerator: chars('1'),
          denominator: chars('2'),
        ).withSlot(0, into),
        FractionNode(numerator: into, denominator: chars('2')),
      );
      expect(
        FractionNode(
          numerator: chars('1'),
          denominator: chars('2'),
        ).withSlot(1, into),
        FractionNode(numerator: chars('1'), denominator: into),
      );
      expect(const SupNode().withSlot(0, into), SupNode(exponent: into));
      expect(const RootNode().withSlot(0, into), RootNode(radicand: into));
      expect(
        RootNode(index: chars('3')).withSlot(0, into),
        RootNode(index: into),
      );
      expect(
        RootNode(index: chars('3')).withSlot(1, into),
        RootNode(index: chars('3'), radicand: into),
      );
      expect(const ParenNode().withSlot(0, into), ParenNode(content: into));
      expect(const AbsNode().withSlot(0, into), AbsNode(content: into));
      expect(
        FuncNode(
          function: const BuiltinRef('nCr'),
          args: [chars('a'), chars('b')],
        ).withSlot(1, into),
        FuncNode(function: const BuiltinRef('nCr'), args: [chars('a'), into]),
      );
      expect(
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('2'),
          args: [chars('x')],
        ).withSlot(0, into),
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: into,
          args: [chars('x')],
        ),
      );
      expect(
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('2'),
          args: [chars('x')],
        ).withSlot(1, into),
        FuncNode(
          function: const BuiltinRef('log_base'),
          base: chars('2'),
          args: [into],
        ),
      );
      expect(const SciExpNode().withSlot(0, into), SciExpNode(exponent: into));
    });

    test('withSlot throws for leaves and a wrong index', () {
      final into = chars('9');
      for (final leaf in [
        const CharNode('1'),
        const SymbolNode(SymbolKind.pi),
        ValueChipNode(value: RationalValue.fromInt(1)),
      ]) {
        expect(() => leaf.withSlot(0, into), throwsArgumentError);
      }
      expect(() => const FractionNode().withSlot(2, into), throwsArgumentError);
      expect(() => const SupNode().withSlot(-1, into), throwsArgumentError);
    });
  });
}
