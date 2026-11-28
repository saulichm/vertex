import 'package:test/test.dart';
import 'package:vertex_math/vertex_math.dart';

/// Test helpers: linear input through to formatted output.
Result<FormattedNumber, MathError> evaluateLinear(
  String linear, {
  AngleMode mode = AngleMode.deg,
  Environment? env,
  FormatSettings? settings,
  Value? ans,
}) {
  final e = env ?? Environment.empty;
  final s = settings ?? const FormatSettings(separator: ',');
  final tokens = LinearLexer.tokenize(linear);
  if (tokens is Err<List<Token>, MathError>) return Err(tokens.error);
  final parsed = Parser.parse(
    (tokens as Ok<List<Token>, MathError>).value,
    userFunctions: e.functions.keys.toSet(),
  );
  if (parsed is Err<Statement, MathError>) return Err(parsed.error);
  final statement = (parsed as Ok<Statement, MathError>).value;
  final resolved = Resolver.resolve(statement, e);
  if (resolved is Err<ResolvedStatement, MathError>) {
    return Err(resolved.error);
  }
  final r = (resolved as Ok<ResolvedStatement, MathError>).value;
  final st = r.statement;
  if (st is! ExprStatement) {
    return const Err(UnexpectedToken(found: 'definition'));
  }
  if (r.isFunctionOfX) {
    return const Err(UnknownName(name: 'x'));
  }
  final value = Evaluator.evaluate(
    st.expr,
    EvalContext(angleMode: mode, env: e, ans: ans),
  );
  if (value is Err<Value, MathError>) return Err(value.error);
  return Ok(Formatter.format((value as Ok<Value, MathError>).value, s));
}

/// Expression of the linear text [linear], which must parse.
Expr parseExprOf(String linear, {Set<String> userFunctions = const {}}) {
  final statement = okValue(
    LinearLexer.tokenize(
      linear,
    ).flatMap((tokens) => Parser.parse(tokens, userFunctions: userFunctions)),
  );
  return (statement as ExprStatement).expr;
}

/// Exact value of `'p/q'` or of a number literal.
RationalValue rat(String s) {
  if (s.contains('/')) {
    final parts = s.split('/');
    return RationalValue(BigInt.parse(parts[0]), BigInt.parse(parts[1]));
  }
  return RationalValue.parse(s);
}

/// Value of a successful [result]; fails the test for an error.
T okValue<T>(Result<T, MathError> result) {
  expect(result, isA<Ok<T, MathError>>(), reason: '$result');
  return (result as Ok<T, MathError>).value;
}

/// Row of [expr] ([astToRow], which must succeed).
MathRow rowOfAst(Expr expr) => okValue(astToRow(expr));

/// Row of [statement] ([statementToRow], which must succeed).
MathRow rowOfStatement(Statement statement) =>
    okValue(statementToRow(statement));

/// The left-deep chain `first + 1 + 1 + …` with [ones] ones, built
/// directly: linear text of that length is rejected by the lexer.
Expr sumChain(Expr first, int ones) {
  var chain = first;
  for (var i = 0; i < ones; i++) {
    chain = Binary(BinaryOp.add, chain, NumberLit(RationalValue.fromInt(1)));
  }
  return chain;
}

/// Expects [linear] to result in [expected] (display form with `=`/`≈`).
void expectDisplay(
  String linear,
  String expected, {
  AngleMode mode = AngleMode.deg,
}) {
  final r = evaluateLinear(linear, mode: mode);
  expect(
    r,
    isA<Ok<FormattedNumber, MathError>>(),
    reason: '$linear should give $expected, error: $r',
  );
  expect(
    (r as Ok<FormattedNumber, MathError>).value.toDisplayString(separator: ','),
    expected,
  );
}

/// Expects [linear] to fail with an error of type [T].
void expectMathError<T extends MathError>(String linear) {
  final r = evaluateLinear(linear);
  expect(
    r,
    isA<Err<FormattedNumber, MathError>>(),
    reason: '$linear should fail',
  );
  expect(
    (r as Err<FormattedNumber, MathError>).error,
    isA<T>(),
    reason: '$linear should return ${T.toString()}',
  );
}
