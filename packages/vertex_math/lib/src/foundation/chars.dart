/// Character classes shared by the editor model, the tokenizer and the
/// linear lexer. All take a string and are `false` unless it is exactly
/// one character of the class.
library;

/// `true` for the digits `0`–`9`.
bool isDigitChar(String c) =>
    c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

/// `true` for the lowercase letters `a`–`z`.
bool isLowerChar(String c) =>
    c.length == 1 && c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 122;

/// `true` for digits and the decimal separators `.` and `,`.
bool isDigitOrSeparatorChar(String c) => isDigitChar(c) || c == '.' || c == ',';

/// `true` for the operator characters `+ − × ÷`.
bool isOperatorChar(String c) => c == '+' || c == '−' || c == '×' || c == '÷';

/// `true` for a hexadecimal digit (`0`–`9`, `a`–`f`, `A`–`F`).
bool isHexChar(String c) {
  if (c.length != 1) return false;
  final u = c.codeUnitAt(0);
  return (u >= 48 && u <= 57) || (u >= 97 && u <= 102) || (u >= 65 && u <= 70);
}

/// Digit value (0–15); only call for hex characters ([isHexChar]).
int hexDigitValue(String c) {
  final u = c.codeUnitAt(0);
  if (u <= 57) return u - 48;
  return u >= 97 ? u - 87 : u - 55;
}

/// Base of the prefix character of a base literal (`b`, `o`, `x`, in
/// either case) or `null`.
int? radixOfBasePrefix(String c) => switch (c) {
  'b' || 'B' => 2,
  'o' || 'O' => 8,
  'x' || 'X' => 16,
  _ => null,
};

/// Scans the digits of a base literal (`0b…`, `0o…`, `0x…`) from
/// [start], the position after the prefix.
///
/// [charAt] returns the character at a position of the source (linear
/// text or an editor row), `null` where there is none. `end` is the
/// position after the last valid digit ([start] if there is none). A
/// letter outside the base ends the literal, because letters can start
/// names (`0b10x` is `2·x`); a decimal digit outside the base is an
/// error and returned as `invalid` (`0b12` → `2`), otherwise the
/// literal would silently be read as something else.
({int end, String? invalid}) scanBaseDigits(
  int start,
  int radix,
  String? Function(int index) charAt,
) {
  var end = start;
  while (true) {
    final c = charAt(end);
    if (c == null || !isHexChar(c)) return (end: end, invalid: null);
    if (hexDigitValue(c) >= radix) {
      return (end: end, invalid: isDigitChar(c) ? c : null);
    }
    end++;
  }
}
