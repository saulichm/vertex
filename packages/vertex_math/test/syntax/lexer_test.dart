import 'package:test/test.dart';
import 'package:vertex_math/src/syntax/tokens.dart';
import 'package:vertex_math/vertex_math.dart';

import '../helpers.dart';

void main() {
  List<Token> toks(String s) =>
      (LinearLexer.tokenize(s) as Ok<List<Token>, MathError>).value;

  group('Lexer', () {
    test('numbers and E notation', () {
      expect(toks('12'), hasLength(1));
      expect((toks('12').first as NumberTok).value, RationalValue.fromInt(12));
      expect(
        (toks('1.5E3').first as NumberTok).value,
        RationalValue.fromInt(1500),
      );
      expect(
        (toks('1,5').first as NumberTok).value,
        RationalValue(BigInt.from(3), BigInt.two),
      );
    });

    test('2e is 2 times e', () {
      final t = toks('2e');
      expect(t, hasLength(2));
      expect(t[0], isA<NumberTok>());
      expect((t[1] as NameTok).name, 'e');
    });

    test('operators and aliases', () {
      expect((toks('+').first as OpTok).kind, OpKind.plus);
      expect((toks('−').first as OpTok).kind, OpKind.minus);
      expect((toks('*').first as OpTok).kind, OpKind.times);
      expect((toks('×').first as OpTok).kind, OpKind.times);
      expect((toks('**').first as OpTok).kind, OpKind.caret);
      expect((toks('^').first as OpTok).kind, OpKind.caret);
      expect((toks(':').first as OpTok).kind, OpKind.div);
      expect((toks(':=')[0] as OpTok).kind, OpKind.assign);
      expect((toks('≔')[0] as OpTok).kind, OpKind.assign);
    });

    test('function names are greedy', () {
      expect((toks('sin').first as NameTok).name, 'sin');
      expect((toks('asin').first as NameTok).name, 'asin');
      expect((toks('asinh').first as NameTok).name, 'asinh');
      expect((toks('log_b').first as NameTok).name, 'log_b');
      expect((toks('nCr').first as NameTok).name, 'nCr');
    });

    test('ab is a times b', () {
      final t = toks('ab');
      expect(t, hasLength(2));
      expect((t[0] as NameTok).name, 'a');
      expect((t[1] as NameTok).name, 'b');
    });

    test('comma heuristic: nCr(5,2) separates', () {
      final t = toks('nCr(5,2)');
      expect(t.whereType<ArgSepTok>(), hasLength(1));
    });

    test('comma heuristic: mod(1,5; 2) decimal', () {
      final t = toks('mod(1,5; 2)');
      expect(t.whereType<ArgSepTok>(), hasLength(1));
      final numbers = t.whereType<NumberTok>().toList();
      expect(numbers[0].value, RationalValue(BigInt.from(3), BigInt.two));
    });

    test('comma heuristic: sin(1,5) decimal', () {
      final t = toks('sin(1,5)');
      expect(t.whereType<ArgSepTok>(), isEmpty);
      expect(t.whereType<NumberTok>(), hasLength(1));
    });

    test('comma heuristic: nested', () {
      final t = toks('nCr(mod(1,5;2),3)');
      expect(t.whereType<ArgSepTok>(), hasLength(2));
    });

    test('absolute value and root', () {
      final abs = toks('|x|');
      expect(abs, hasLength(1));
      expect(abs[0], isA<AbsTok>());
      expect(toks('√2')[0], isA<SqrtTok>());
      expect((toks('π').first as NameTok).name, 'pi');
    });

    test('absolute value with a decimal comma in a 2-argument group', () {
      final t = toks('nCr(|1,5|,2)');
      expect(t.whereType<ArgSepTok>(), hasLength(1));
      final abs = t.whereType<AbsTok>().single;
      expect(abs.content.tokens.whereType<NumberTok>(), hasLength(1));
    });

    test('open absolute value → incomplete', () {
      final r = LinearLexer.tokenize('|x');
      expect(
        (r as Err<List<Token>, MathError>).error,
        isA<IncompleteExpression>(),
      );
    });

    test('invalid characters', () {
      expect(LinearLexer.tokenize('2&3'), isA<Err<List<Token>, MathError>>());
      expect(LinearLexer.tokenize('A'), isA<Err<List<Token>, MathError>>());
      expect(LinearLexer.tokenize(')'), isA<Err<List<Token>, MathError>>());
    });

    test('base literals 0b/0o/0x', () {
      NumberTok num(String s) => toks(s).single as NumberTok;
      expect(num('0b101').value, RationalValue.fromInt(5));
      expect(num('0B101').value, RationalValue.fromInt(5));
      expect(num('0o17').value, RationalValue.fromInt(15));
      expect(num('0O17').value, RationalValue.fromInt(15));
      expect(num('0xFF').value, RationalValue.fromInt(255));
      expect(num('0Xff').value, RationalValue.fromInt(255));
      expect(num('0x1A3f').value, RationalValue.fromInt(6719));
      // Large hex values stay exact (BigInt).
      expect(
        num('0xFFFFFFFFFFFFFFFF').value,
        RationalValue(BigInt.parse('18446744073709551615'), BigInt.one),
      );
    });

    test('a base literal computes with and mixes bases', () {
      final t = toks('0x10+0b1');
      expect(t.whereType<NumberTok>().map((n) => n.value), [
        RationalValue.fromInt(16),
        RationalValue.fromInt(1),
      ]);
    });

    test('0x without a digit stays 0 times x (parity)', () {
      for (final s in ['0x', '0x+1', '0b']) {
        final t = toks(s);
        expect(t.first, isA<NumberTok>());
        expect((t.first as NumberTok).value, RationalValue.fromInt(0));
      }
      final t = toks('0x');
      expect(t, hasLength(2));
      expect((t[1] as NameTok).name, 'x');
      // Mixed: literal in front, fallback behind.
      final mixed = toks('0o17+0b');
      expect((mixed[0] as NumberTok).value, RationalValue.fromInt(15));
      expect((mixed[2] as NumberTok).value, RationalValue.fromInt(0));
      expect((mixed[3] as NameTok).name, 'b');
    });

    test('a letter ends the literal (0b10x is 2 times x)', () {
      final t = toks('0b10x');
      expect(t, hasLength(2));
      expect((t[0] as NumberTok).value, RationalValue.fromInt(2));
      expect((t[1] as NameTok).name, 'x');
    });

    test('an invalid base digit is an error', () {
      for (final s in ['0b12', '0o78', '0b2']) {
        final r = LinearLexer.tokenize(s);
        expect(r, isA<Err<List<Token>, MathError>>(), reason: s);
        expect(
          (r as Err<List<Token>, MathError>).error,
          isA<UnexpectedToken>(),
          reason: s,
        );
      }
    });

    test('open parenthesis → incomplete', () {
      final r = LinearLexer.tokenize('sin(30');
      expect(r, isA<Err<List<Token>, MathError>>());
      expect(
        (r as Err<List<Token>, MathError>).error,
        isA<IncompleteExpression>(),
      );
    });

    test('huge E exponents do not run out of memory', () {
      final t = toks('1e99999999999999999999');
      expect(t, hasLength(1));
      final v = (t.first as NumberTok).value;
      expect(v.num.bitLength, greaterThan(4096));
    });

    test('large E exponents are clamped (fast, same result)', () {
      final sw = Stopwatch()..start();
      final big = (toks('1e999999').first as NumberTok).value;
      final small = (toks('1e-999999').first as NumberTok).value;
      expect(sw.elapsedMilliseconds, lessThan(500));
      expect(big.num.bitLength, greaterThan(4096));
      expect(small.den.bitLength, greaterThan(4096));
      // Exact within the limit.
      expect(
        (toks('2.5e3').first as NumberTok).value,
        RationalValue.fromInt(2500),
      );
    });
  });

  group('separators and absolute values', () {
    test('parentheses in an absolute value', () {
      final t =
          (LinearLexer.tokenize('|(1,2)|') as Ok<List<Token>, MathError>).value;
      expect(t, hasLength(1));
      expect(t.first, isA<AbsTok>());
    });

    test('leading comma as decimal', () {
      final t =
          (LinearLexer.tokenize(',5') as Ok<List<Token>, MathError>).value;
      expect((t.first as NumberTok).value, rat('1/2'));
    });

    test('lone comma and underscore', () {
      expect(LinearLexer.tokenize('1+,'), isA<Err<List<Token>, MathError>>());
      expect(LinearLexer.tokenize('_'), isA<Err<List<Token>, MathError>>());
    });
  });

  group('length limit', () {
    test('text up to the limit tokenizes', () {
      final digits = '9' * LinearLexer.maxLength;
      final tokens = okValue(LinearLexer.tokenize(digits));
      expect(tokens, hasLength(1));
      expect((tokens.single as NumberTok).value.num.toString(), digits);
    });

    test('longer text is rejected before it is read', () {
      final watch = Stopwatch()..start();
      for (final text in [
        '9' * (LinearLexer.maxLength + 1),
        '9' * 5000000,
        '0.${'0' * 5000000}1',
        '0x${'f' * 5000000}',
        '1${'+1' * 1000000}',
        ' ' * (LinearLexer.maxLength + 1),
      ]) {
        expect(
          LinearLexer.tokenize(text),
          const Err<List<Token>, MathError>(InputTooLong()),
        );
      }
      // A five-million-digit literal alone would convert for minutes.
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });
  });
}
