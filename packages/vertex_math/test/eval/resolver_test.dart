import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

void main() {
  group('Resolver', () {
    test('function definition collects dependencies', () {
      final r = Resolver.resolve(
        FuncDefinition('f', 'x', parseExprOf('a*x+1')),
        Environment(variables: {'a': RationalValue.fromInt(2)}),
      );
      final resolved = (r as Ok<ResolvedStatement, MathError>).value;
      expect(resolved.freeVariables, {'x'});
      expect(resolved.variableDeps, {'a'});
    });

    test('invalid definition names', () {
      final r = Resolver.resolve(
        VarDefinition('ab', NumberLit(RationalValue.fromInt(1))),
        Environment.empty,
      );
      expect(
        (r as Err<ResolvedStatement, MathError>).error,
        isA<InvalidDefinition>(),
      );
      final r2 = Resolver.resolve(
        FuncDefinition('f', 'y', const VarRef('y')),
        Environment.empty,
      );
      expect(
        (r2 as Err<ResolvedStatement, MathError>).error,
        isA<InvalidDefinition>(),
      );
    });

    test('call of an unknown function', () {
      final r = Resolver.resolve(
        ExprStatement(
          Call(const UserFunctionRef('z'), [
            NumberLit(RationalValue.fromInt(1)),
          ]),
        ),
        Environment.empty,
      );
      expect(
        (r as Err<ResolvedStatement, MathError>).error,
        isA<UnknownName>(),
      );
    });
  });
}
