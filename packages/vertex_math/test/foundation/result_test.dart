import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  group('Result', () {
    test('Ok carries a value', () {
      const r = Ok<int, String>(42);
      expect(r.isOk, isTrue);
      expect(r.isErr, isFalse);
      expect(r.unwrapOr(0), 42);
    });

    test('Err carries an error', () {
      const r = Err<int, String>('boom');
      expect(r.isOk, isFalse);
      expect(r.isErr, isTrue);
      expect(r.unwrapOr(0), 0);
    });

    test('map only maps Ok', () {
      expect(
        const Ok<int, String>(2).map((v) => v * 3),
        const Ok<int, String>(6),
      );
      expect(
        const Err<int, String>('e').map((v) => v * 3),
        const Err<int, String>('e'),
      );
    });

    test('flatMap chains', () {
      Result<int, String> f(int v) => v > 0 ? Ok(v) : const Err('neg');
      expect(const Ok<int, String>(1).flatMap(f), const Ok<int, String>(1));
      expect(
        const Ok<int, String>(-1).flatMap(f),
        const Err<int, String>('neg'),
      );
      expect(
        const Err<int, String>('e').flatMap(f),
        const Err<int, String>('e'),
      );
    });

    test('value equality', () {
      expect(const Ok<int, String>(1), const Ok<int, String>(1));
      expect(const Ok<int, String>(1), isNot(const Ok<int, String>(2)));
      expect(const Err<int, String>('a'), const Err<int, String>('a'));
    });
  });
}
