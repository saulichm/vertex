import '../foundation/function_ref.dart';
import '../number/format.dart';
import '../syntax/builtins.dart';
import 'nodes.dart';

/// Spoken text from the editor tree (concept 10.13).
///
/// Example: "fraction, numerator 1, denominator x plus 2, end of
/// fraction". Function names come from the registry
/// ([BuiltinFunction.speech]); structure words are stored as
/// [SpeechWords]. Empty rows and slots are called "empty".
String toSpeech(MathRow row) {
  const words = SpeechWords.english;
  return _row(row, words);
}

/// Structure words for [toSpeech].
final class SpeechWords {
  const SpeechWords({
    required this.empty,
    required this.fraction,
    required this.numerator,
    required this.denominator,
    required this.endFraction,
    required this.power,
    required this.root,
    required this.rootIndex,
    required this.of,
    required this.openParen,
    required this.closeParen,
    required this.abs,
    required this.sciExp,
    required this.decimal,
    required this.plus,
    required this.minus,
    required this.times,
    required this.dividedBy,
    required this.equals,
    required this.pi,
    required this.euler,
    required this.ans,
    required this.assign,
    required this.degree,
    required this.percent,
    required this.factorial,
    required this.base,
  });

  static const SpeechWords english = SpeechWords(
    empty: 'empty',
    fraction: 'fraction',
    numerator: 'numerator',
    denominator: 'denominator',
    endFraction: 'end of fraction',
    power: 'to the power of',
    root: 'root',
    rootIndex: 'index',
    of: 'of',
    openParen: 'open parenthesis',
    closeParen: 'close parenthesis',
    abs: 'absolute value of',
    sciExp: 'times 10 to the',
    decimal: 'point',
    plus: 'plus',
    minus: 'minus',
    times: 'times',
    dividedBy: 'divided by',
    equals: 'equals',
    pi: 'pi',
    euler: 'e',
    ans: 'ans',
    assign: 'defined as',
    degree: 'degrees',
    percent: 'percent',
    factorial: 'factorial',
    base: 'base',
  );

  final String empty;
  final String fraction;
  final String numerator;
  final String denominator;
  final String endFraction;
  final String power;
  final String root;
  final String rootIndex;
  final String of;
  final String openParen;
  final String closeParen;
  final String abs;
  final String sciExp;
  final String decimal;
  final String plus;
  final String minus;
  final String times;
  final String dividedBy;
  final String equals;
  final String pi;
  final String euler;
  final String ans;
  final String assign;
  final String degree;
  final String percent;
  final String factorial;
  final String base;
}

String _row(MathRow row, SpeechWords words) {
  if (row.nodes.isEmpty) return words.empty;
  final parts = <String>[];
  final number = StringBuffer();
  void flush() {
    if (number.isEmpty) return;
    parts.add(number.toString());
    number.clear();
  }

  for (final node in row.nodes) {
    // A digit sequence is one number ("90", not "9 0"); the separator is
    // written as a point, which screen readers speak as a decimal.
    if (node is CharNode && _isNumberChar(node.char)) {
      number.write(_isSeparator(node.char) ? '.' : node.char);
      continue;
    }
    flush();
    parts.add(_node(node, words));
  }
  flush();
  return parts.join(' ');
}

bool _isSeparator(String c) => c == '.' || c == ',';

bool _isNumberChar(String c) =>
    _isSeparator(c) ||
    (c.length == 1 && c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57);

String _node(MathNode node, SpeechWords words) {
  return switch (node) {
    CharNode(:final char) => _char(char, words),
    SymbolNode(:final kind) => switch (kind) {
      SymbolKind.pi => words.pi,
      SymbolKind.e => words.euler,
      SymbolKind.ans => words.ans,
      SymbolKind.assign => words.assign,
      SymbolKind.degree => words.degree,
      SymbolKind.percent => words.percent,
      SymbolKind.factorial => words.factorial,
    },
    FractionNode(:final whole, :final numerator, :final denominator) =>
      '${whole == null ? '' : '${_row(whole, words)} and '}'
          '${words.fraction}, ${words.numerator} ${_row(numerator, words)}, '
          '${words.denominator} ${_row(denominator, words)}, '
          '${words.endFraction}',
    SupNode(:final exponent) => '${words.power} ${_row(exponent, words)}',
    RootNode(:final index, :final radicand) =>
      index == null
          ? '${words.root} ${words.of} ${_row(radicand, words)}'
          : '${words.root}, ${words.rootIndex} ${_row(index, words)}, '
                '${words.of} ${_row(radicand, words)}',
    ParenNode(:final content) =>
      '${words.openParen} ${_row(content, words)} ${words.closeParen}',
    AbsNode(:final content) => '${words.abs} ${_row(content, words)}',
    FuncNode(:final function, :final base, :final args) => _func(
      function,
      base,
      args,
      words,
    ),
    SciExpNode(:final exponent) => '${words.sciExp} ${_row(exponent, words)}',
    // 4 digits are enough when spoken; read as one number.
    ValueChipNode(:final value) => _row(
      MathRow([
        for (final c in Formatter.formatDoubleSig(value.toDouble, 4).split(''))
          CharNode(c),
      ]),
      words,
    ),
  };
}

String _func(
  FunctionRef function,
  MathRow? base,
  List<MathRow> args,
  SpeechWords words,
) {
  final name = switch (function) {
    UserFunctionRef(:final name) => name,
    BuiltinRef(:final id) => Builtins.byId[id]?.speech ?? id,
  };
  final buffer = StringBuffer(name);
  if (base != null) {
    buffer.write(', ${words.base} ${_row(base, words)}');
  }
  if (args.isNotEmpty) {
    buffer.write(' ${words.of} ${args.map((a) => _row(a, words)).join(', ')}');
  }
  return buffer.toString();
}

String _char(String char, SpeechWords words) => switch (char) {
  '.' || ',' => words.decimal,
  '+' => words.plus,
  '-' || '−' => words.minus,
  '*' || '×' => words.times,
  '/' || '÷' => words.dividedBy,
  '=' => words.equals,
  _ => char,
};
