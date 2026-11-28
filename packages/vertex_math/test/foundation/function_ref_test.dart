import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  group('FunctionRef', () {
    test('a builtin and a user function of the same name differ', () {
      expect(const BuiltinRef('f'), isNot(const UserFunctionRef('f')));
      expect(const BuiltinRef('sin'), const BuiltinRef('sin'));
      expect(const UserFunctionRef('f'), const UserFunctionRef('f'));
      expect(
        const BuiltinRef('sin').hashCode,
        const BuiltinRef('sin').hashCode,
      );
      expect(
        <FunctionRef>{}
          ..add(const UserFunctionRef('f'))
          ..add(UserFunctionRef('f'.toLowerCase())),
        hasLength(1),
      );
    });

    test('id is the registry ID or the prefixed name', () {
      expect(const BuiltinRef('log_base').id, 'log_base');
      expect(const UserFunctionRef('f').id, 'user:f');
      expect('${const UserFunctionRef('g')}', 'user:g');
    });

    test('parse reads the id form back', () {
      for (final FunctionRef ref in const [
        BuiltinRef('sin'),
        BuiltinRef('nCr'),
        UserFunctionRef('f'),
        UserFunctionRef(''),
      ]) {
        expect(FunctionRef.parse(ref.id), ref);
      }
      expect(FunctionRef.parse('user:xy'), const UserFunctionRef('xy'));
      expect(FunctionRef.parse('users'), const BuiltinRef('users'));
    });

    test('the registry hands out references to its builtins', () {
      for (final builtin in Builtins.all) {
        expect(builtin.ref, BuiltinRef(builtin.id));
      }
    });
  });
}
