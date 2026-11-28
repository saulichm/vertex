import 'package:test/test.dart';
import 'package:vertex_math/src/syntax/tokens.dart';
import 'package:vertex_math/testing.dart';
import 'package:vertex_math/vertex_math.dart';

/// Equality, hash and debug output of the data classes.
void main() {
  group('cursor', () {
    test('PathStep', () {
      expect(PathStep(1, 0), PathStep(1, 0));
      expect(PathStep(1, 0), isNot(PathStep(1, 1)));
      expect(PathStep(1, 0).hashCode, PathStep(1, 0).hashCode);
      expect(PathStep(1, 0).toString(), '(1,0)');
    });

    test('EditorPath', () {
      final empty = EditorPath();
      expect(empty.isRoot, isTrue);
      expect(empty.toString(), '<root>');
      final p = EditorPath([PathStep(2, 1)]);
      expect(p.isRoot, isFalse);
      expect(p, EditorPath([PathStep(2, 1)]));
      expect(p, isNot(empty));
      expect(p, isNot(EditorPath([PathStep(2, 0)])));
      expect(p, isNot(EditorPath([PathStep(2, 1), PathStep(0, 0)])));
      expect(p.hashCode, EditorPath([PathStep(2, 1)]).hashCode);
      expect(p.toString(), '(2,1)');
      expect(empty.child(PathStep(0, 0)), EditorPath([PathStep(0, 0)]));
      expect(p, isNot('not a path'));
    });

    test('Cursor', () {
      final c = Cursor(EditorPath(), 3);
      expect(c, Cursor(EditorPath(), 3));
      expect(c, isNot(Cursor(EditorPath(), 2)));
      expect(c, isNot(Cursor(EditorPath([PathStep(0, 0)]), 3)));
      expect(c.hashCode, Cursor(EditorPath(), 3).hashCode);
      expect(c.toString(), '<root>:3');
      expect(c, isNot('not a cursor'));
    });
  });

  group('MathError', () {
    test('equality and output', () {
      final errors = <MathError>[
        IncompleteExpression(),
        UnexpectedToken(found: 'x'),
        InvalidDefinition(reason: 'lhs'),
        DivisionByZero(),
        DomainError(fn: 'ln'),
        UndefinedError(fn: 'tan', arg: '90°'),
        OverflowError(),
        UnknownName(name: 'a'),
        FunctionWithoutCall(name: 'f'),
        CircularDefinition(chain: ['f', 'g']),
        InvalidArgument(fn: 'nCr', reason: 'order'),
        ReservedName(name: 'x'),
        RecursionTooDeep(),
        InputTooLong(),
      ];
      for (final e in errors) {
        expect(e.toString(), isNotEmpty);
        expect(e.hashCode, isA<int>());
      }
      expect(DivisionByZero(), DivisionByZero());
      expect(DivisionByZero(), isNot(OverflowError()));
      expect(UnknownName(name: 'a'), UnknownName(name: 'a'));
      expect(UnknownName(name: 'a'), isNot(UnknownName(name: 'b')));
      expect(
        CircularDefinition(chain: ['f']),
        CircularDefinition(chain: ['f']),
      );
      expect(
        CircularDefinition(chain: ['f']),
        isNot(CircularDefinition(chain: ['g'])),
      );
      expect(
        CircularDefinition(chain: ['f']),
        isNot(CircularDefinition(chain: ['f', 'g'])),
      );
      expect(DivisionByZero(), isNot('not an error'));
      expect(UnexpectedToken(found: 'a'), isNot(UnexpectedToken(found: 'b')));
      expect(
        InvalidDefinition(reason: 'lhs'),
        isNot(InvalidDefinition(reason: 'param')),
      );
      expect(IncompleteExpression(), IncompleteExpression());
      expect(
        IncompleteExpression(),
        isNot(IncompleteExpression(at: EditorPath())),
      );
      expect(DomainError(fn: 'ln'), DomainError(fn: 'ln'));
      expect(DomainError(fn: 'ln'), isNot(DomainError(fn: 'log')));
      expect(
        UndefinedError(fn: 'tan', arg: '90°'),
        UndefinedError(fn: 'tan', arg: '90°'),
      );
      expect(
        UndefinedError(fn: 'tan', arg: '90°'),
        isNot(UndefinedError(fn: 'tan', arg: '0°')),
      );
      expect(
        UndefinedError(fn: 'tan', arg: '90°'),
        isNot(UndefinedError(fn: 'cot', arg: '90°')),
      );
      expect(OverflowError(), OverflowError());
      expect(OverflowError(), isNot(OverflowError(at: EditorPath())));
      expect(FunctionWithoutCall(name: 'f'), FunctionWithoutCall(name: 'f'));
      expect(
        FunctionWithoutCall(name: 'f'),
        isNot(FunctionWithoutCall(name: 'g')),
      );
      expect(
        InvalidArgument(fn: 'nCr', reason: 'order'),
        InvalidArgument(fn: 'nCr', reason: 'order'),
      );
      expect(
        InvalidArgument(fn: 'nCr', reason: 'order'),
        isNot(InvalidArgument(fn: 'nCr', reason: 'range')),
      );
      expect(ReservedName(name: 'x'), ReservedName(name: 'x'));
      expect(ReservedName(name: 'x'), isNot(ReservedName(name: 'y')));
      expect(RecursionTooDeep(), RecursionTooDeep());
      expect(RecursionTooDeep(), isNot(RecursionTooDeep(at: EditorPath())));
      expect(InputTooLong(), InputTooLong());
      expect(InputTooLong(), isNot(InputTooLong(at: EditorPath())));
      expect(InputTooLong(), isNot(RecursionTooDeep()));
      expect(IncompleteExpression(), isNot(DomainError(fn: 'ln')));
    });
  });

  group('AST', () {
    test('equality and output', () {
      final one = NumberLit(RationalValue.fromInt(1));
      expect(one, NumberLit(RationalValue.fromInt(1)));
      expect(one, isNot(NumberLit(RationalValue.fromInt(2))));
      expect(one.toString(), contains('1'));
      expect(one.hashCode, isA<int>());

      expect(ConstRef(MathConst.pi), ConstRef(MathConst.pi));
      expect(ConstRef(MathConst.pi), isNot(ConstRef(MathConst.e)));
      expect(VarRef('x'), VarRef('x'));
      expect(VarRef('x'), isNot(VarRef('y')));
      expect(AnsRef(), AnsRef());
      expect(AnsRef().hashCode, isA<int>());
      expect(ConstRef(MathConst.pi).hashCode, isA<int>());
      expect(ConstRef(MathConst.pi).toString(), isNotEmpty);
      expect(VarRef('x').hashCode, isA<int>());
      expect(VarRef('x').toString(), isNotEmpty);
      expect(AnsRef().toString(), isNotEmpty);
      expect(ValueLit(RationalValue.fromInt(1)).hashCode, isA<int>());
      expect(ValueLit(RationalValue.fromInt(1)).toString(), isNotEmpty);
      expect(
        ValueLit(RationalValue.fromInt(1)),
        ValueLit(RationalValue.fromInt(1)),
      );
      expect(
        ValueLit(RationalValue.fromInt(1)),
        isNot(ValueLit(RationalValue.fromInt(2))),
      );

      final neg = Unary(UnaryOp.neg, one);
      expect(neg, Unary(UnaryOp.neg, NumberLit(RationalValue.fromInt(1))));
      expect(neg, isNot(one));
      expect(neg.toString(), contains('neg'));
      expect(neg.hashCode, isA<int>());

      final bin = Binary(BinaryOp.add, one, one);
      expect(bin, Binary(BinaryOp.add, one, one));
      expect(bin, isNot(Binary(BinaryOp.sub, one, one)));
      expect(bin.toString(), contains('add'));
      expect(bin.hashCode, isA<int>());

      final post = Postfix(PostfixOp.factorial, one);
      expect(post, Postfix(PostfixOp.factorial, one));
      expect(post, isNot(Postfix(PostfixOp.percent, one)));
      expect(post.hashCode, isA<int>());
      expect(post.toString(), isNotEmpty);

      final pct = PercentOf(BinaryOp.add, one, one);
      expect(pct, PercentOf(BinaryOp.add, one, one));
      expect(pct, isNot(PercentOf(BinaryOp.sub, one, one)));
      expect(pct.toString(), contains('PercentOf'));
      expect(pct.hashCode, isA<int>());

      final call = Call(const BuiltinRef('sin'), [one]);
      expect(call, Call(const BuiltinRef('sin'), [one]));
      expect(call, isNot(Call(const BuiltinRef('cos'), [one])));
      expect(call, isNot(Call(const BuiltinRef('sin'), [one, one])));
      expect(call, isNot(one));
      expect(call.toString(), contains('sin'));
      expect(call.hashCode, isA<int>());

      final root = RootExpr(null, one);
      expect(root, RootExpr(null, one));
      expect(root, isNot(RootExpr(one, one)));
      expect(root.toString(), contains('RootExpr'));
      expect(root.hashCode, isA<int>());

      expect(ExprStatement(one), ExprStatement(one));
      expect(ExprStatement(one), isNot(ExprStatement(post)));
      expect(ExprStatement(one).hashCode, isA<int>());
      expect(ExprStatement(one).toString(), isNotEmpty);
      expect(
        VarDefinition('a', NumberLit(RationalValue.fromInt(0))),
        isNot(ExprStatement(one)),
      );
      final varDef = VarDefinition('a', one);
      expect(varDef, VarDefinition('a', one));
      expect(varDef, isNot(VarDefinition('b', one)));
      expect(varDef.toString(), contains('VarDefinition'));
      expect(varDef.hashCode, isA<int>());
      final funDef = FuncDefinition('f', 'x', one);
      expect(funDef, FuncDefinition('f', 'x', one));
      expect(funDef, isNot(FuncDefinition('g', 'x', one)));
      expect(funDef, isNot(FuncDefinition('f', 'y', one)));
      expect(funDef.toString(), contains('FuncDefinition'));
      expect(funDef.hashCode, isA<int>());
    });
  });

  group('tokens', () {
    test('toString of all token kinds', () {
      final empty = SlotStream([]);
      final tokens = <Token>[
        NumberTok(RationalValue.fromInt(1)),
        NameTok('x'),
        AnsTok(),
        ValueChipTok(RationalValue.fromInt(2)),
        OpTok(OpKind.plus),
        PostfixTok(PostfixKind.factorial),
        LParenTok(),
        RParenTok(),
        ArgSepTok(),
        SqrtTok(),
        FractionTok(empty, empty),
        SupTok(empty),
        SciExpTok(empty),
        RootTok(null, empty),
        ParenTok(empty),
        AbsTok(empty),
        FuncTok(const BuiltinRef('sin'), [empty]),
        UserfuncHeadTok('f'),
      ];
      for (final t in tokens) {
        expect(t.toString(), isNotEmpty);
      }
      expect(empty.isEmpty, isTrue);
    });

    test('S-expression special forms', () {
      expect(toSExpr(ExprStatement(ValueLit(RealValue(0.5)))), 'chip(≈0.5)');
      expect(
        toSExpr(
          ExprStatement(
            PercentOf(
              BinaryOp.sub,
              NumberLit(RationalValue.fromInt(200)),
              NumberLit(RationalValue.fromInt(10)),
            ),
          ),
        ),
        '(percentOf - 200 10)',
      );
      expect(
        toSExpr(ExprStatement(Call(const UserFunctionRef('f'), [VarRef('x')]))),
        '(user:f x)',
      );
      expect(
        toSExpr(
          ExprStatement(
            RootExpr(NumberLit(RationalValue.fromInt(3)), VarRef('x')),
          ),
        ),
        '(root 3 x)',
      );
      expect(
        toSExpr(ExprStatement(Postfix(PostfixOp.degree, VarRef('x')))),
        '(° x)',
      );
      expect(toSExpr(ExprStatement(AnsRef())), 'ans');
      expect(
        toSExpr(ExprStatement(Unary(UnaryOp.neg, VarRef('x')))),
        '(neg x)',
      );
    });
  });

  group('format model', () {
    test('FormattedNumber equality', () {
      final a = FormattedNumber(
        negative: false,
        integerDigits: '1',
        fractionDigits: '5',
        exponent: null,
        isExact: true,
        fraction: null,
      );
      final b = FormattedNumber(
        negative: false,
        integerDigits: '1',
        fractionDigits: '5',
        exponent: null,
        isExact: true,
        fraction: null,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(
          FormattedNumber(
            negative: true,
            integerDigits: '1',
            fractionDigits: '5',
            exponent: null,
            isExact: true,
            fraction: null,
          ),
        ),
      );
      expect(a.toString(), '= 1.5');
    });

    test('Result addition', () {
      expect(Ok<int, String>(1).hashCode, isA<int>());
      expect(Err<int, String>('e').hashCode, isA<int>());
      expect(Ok<int, String>(1).toString(), 'Ok(1)');
      expect(Err<int, String>('e').toString(), 'Err(e)');
    });

    test('Value addition', () {
      expect(RationalValue.fromInt(-3).sign, -1);
      expect(RationalValue.fromInt(0).sign, 0);
      expect(RationalValue.fromInt(3).sign, 1);
      expect(RationalValue(BigInt.two, BigInt.two).hashCode, isA<int>());
      expect(RealValue(0.5).hashCode, isA<int>());
      expect(RealValue(0.5).toString(), '≈0.5');
      expect(() => RationalValue.parse('-'), throwsFormatException);
    });
  });
}
