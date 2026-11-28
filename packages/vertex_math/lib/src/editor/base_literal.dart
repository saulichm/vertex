import '../foundation/chars.dart';
import '../foundation/result.dart';
import '../number/value.dart';
import 'nodes.dart';

/// Recognized base literal: end (exclusive), value and source text.
typedef BaseLiteral = ({int end, RationalValue value, String text});

/// `true` if a base literal can start at [index]: `0` at the start of
/// a digit sequence (start of row, or predecessor not a digit/separator).
bool isBaseLiteralStart(MathRow row, int index) {
  if (index < 0 || index >= row.length) return false;
  final node = row[index];
  if (node is! CharNode || node.char != '0') return false;
  if (index == 0) return true;
  final prev = row[index - 1];
  return prev is! CharNode || !isDigitOrSeparatorChar(prev.char);
}

/// The character of the [CharNode] at [index] of [row], `null` for any
/// other node or position. Editor rows hold no upper-case letters (the
/// linear lexer accepts `0XAF` on its own), so one is no digit here.
String? _charAt(MathRow row, int index) {
  if (index < 0 || index >= row.length) return null;
  final node = row[index];
  if (node is! CharNode || node.char != node.char.toLowerCase()) return null;
  return node.char;
}

/// Reads a base literal from [index] (`row[index]` is `0`).
///
/// Semantics as in the linear lexer ([scanBaseDigits]): prefix
/// `b`/`o`/`x`, then at least one valid digit; invalid digits are
/// errors (`0b12` → `2`), invalid letters end the literal (`0b10x` is
/// `2·x`), anything else (no prefix, no valid digit) is not a literal
/// (`Ok(null)` → decimal fallback).
Result<BaseLiteral?, String> scanBaseLiteral(MathRow row, int index) {
  final prefix = _charAt(row, index + 1);
  final radix = prefix == null ? null : baseOfPrefix(prefix);
  if (prefix == null || radix == null) return const Ok(null);
  // The third character must be a hex character, otherwise decimal
  // fallback (`0x+1` stays `0·x+1`).
  final third = _charAt(row, index + 2);
  if (third == null || !isHexChar(third)) return const Ok(null);
  final scan = scanBaseDigits(index + 2, radix, (i) => _charAt(row, i));
  final invalid = scan.invalid;
  if (invalid != null) return Err(invalid);
  if (scan.end == index + 2) return const Ok(null);
  final digits = [
    for (var k = index + 2; k < scan.end; k++) (row[k] as CharNode).char,
  ].join();
  return Ok((
    end: scan.end,
    value: RationalValue(BigInt.parse(digits, radix: radix), BigInt.one),
    text: '0$prefix$digits',
  ));
}

/// Position of a base literal in a row: [start] is the `0`, the digits
/// are in `[start + 2, end)` (possibly empty: only the prefix typed).
typedef BaseLiteralSpan = ({int start, int end, int radix});

/// Base of a prefix character (`b`/`o`/`x`) or `null`.
///
/// Lower case only: editor rows hold no upper-case letters (the linear
/// lexer accepts `0XAF` on its own).
int? baseOfPrefix(String c) =>
    c == c.toLowerCase() ? radixOfBasePrefix(c) : null;

/// Prefix character for [radix] (`0b`, `0o`, `0x` without the `0`).
String prefixOfBase(int radix) => switch (radix) {
  2 => 'b',
  8 => 'o',
  16 => 'x',
  _ => throw ArgumentError.value(radix, 'radix', 'only 2, 8 or 16'),
};

/// All base literals in [row], left to right.
///
/// Like [scanBaseLiteral], but a prefix without a digit counts as well
/// (the literal is just being typed); digits outside the base end it.
List<BaseLiteralSpan> baseLiteralSpans(MathRow row) {
  final spans = <BaseLiteralSpan>[];
  var i = 0;
  while (i + 1 < row.length) {
    final prefix = _charAt(row, i + 1);
    final radix = prefix == null ? null : baseOfPrefix(prefix);
    if (radix == null || !isBaseLiteralStart(row, i)) {
      i++;
      continue;
    }
    var end = i + 2;
    while (true) {
      final c = _charAt(row, end);
      if (c == null || !isDigitOfBase(c, radix)) break;
      end++;
    }
    spans.add((start: i, end: end, radix: radix));
    i = end;
  }
  return spans;
}

/// Base literal containing cursor position [index] (between prefix and
/// end of literal, both inclusive), or `null`.
BaseLiteralSpan? baseLiteralAt(MathRow row, int index) {
  for (final span in baseLiteralSpans(row)) {
    if (index >= span.start + 2 && index <= span.end) return span;
    if (span.start >= index) break;
  }
  return null;
}

/// `true` if [c] is a digit (`0`–`9`, `a`–`f`) with a value < [radix].
bool isDigitOfBase(String c, int radix) =>
    isHexChar(c) && c == c.toLowerCase() && hexDigitValue(c) < radix;
