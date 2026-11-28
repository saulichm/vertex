import '../foundation/chars.dart';
import '../foundation/function_ref.dart';
import '../foundation/path.dart';
import '../number/value.dart';
import '../syntax/builtins.dart';
import 'cursor.dart';
import 'nodes.dart';
import 'state.dart';

/// Compact JSON serialization for editor trees (concept 11.1).
///
/// Format: `{"t":"row","n":[…]}`, nodes with a `"t"` tag (`c`, `sym`,
/// `frac`, `sup`, `root`, `paren`, `abs`, `fn`, `sci`, `chip`).
/// Rational values as `{"r":["numerator","denominator"]}`, real ones as
/// `{"d":…}`.
///
/// [rowFromJson]/[stateFromJson]/[cursorFromJson] throw
/// [FormatException] for a wrong shape (like `dart:convert`).
abstract final class EditorJson {
  /// Serializes [row].
  static Map<String, Object?> rowToJson(MathRow row) => {
    't': 'row',
    'n': [for (final node in row.nodes) _nodeToJson(node)],
  };

  /// Maximum nesting depth [rowFromJson] accepts.
  ///
  /// Above the parser limit, so every row that can be evaluated loads;
  /// deeper documents are damaged or hostile and would otherwise
  /// overflow the stack.
  static const int maxDepth = 300;

  /// Deserializes a row (throws [FormatException]).
  static MathRow rowFromJson(Object? json) => _rowFromJson(json, 0);

  static MathRow _rowFromJson(Object? json, int depth) {
    if (depth > maxDepth) {
      throw const FormatException('row: nested too deeply');
    }
    final map = _asMap(json, 'row');
    _checkTag(map, 'row');
    final nodes = _asList(map['n'], 'row.n');
    return MathRow([for (final n in nodes) _nodeFromJson(n, depth + 1)]);
  }

  /// Serializes [state].
  static Map<String, Object?> stateToJson(EditorState state) => {
    'root': rowToJson(state.root),
    'cursor': cursorToJson(state.cursor),
    if (state.markedStructure != null)
      'mark': _pathToJson(state.markedStructure!),
  };

  /// Deserializes a state (throws [FormatException]).
  static EditorState stateFromJson(Object? json) {
    final map = _asMap(json, 'state');
    return EditorState(
      root: rowFromJson(map['root']),
      cursor: cursorFromJson(map['cursor']),
      markedStructure: map.containsKey('mark')
          ? _pathFromJson(map['mark'])
          : null,
    );
  }

  /// Serializes [cursor].
  static Map<String, Object?> cursorToJson(Cursor cursor) => {
    'p': _pathToJson(cursor.row),
    'i': cursor.index,
  };

  /// Deserializes a cursor (throws [FormatException]).
  static Cursor cursorFromJson(Object? json) {
    final map = _asMap(json, 'cursor');
    return Cursor(_pathFromJson(map['p']), _asInt(map['i'], 'cursor.i'));
  }

  static List<List<int>> _pathToJson(EditorPath path) => [
    for (final s in path.steps) [s.nodeIndex, s.slotIndex],
  ];

  static EditorPath _pathFromJson(Object? json) {
    final list = _asList(json, 'path');
    final steps = <PathStep>[];
    for (final s in list) {
      final pair = _asList(s, 'path.step');
      if (pair.length != 2) {
        throw const FormatException('path.step needs 2 numbers');
      }
      final node = _asInt(pair[0], 'path.step.node');
      final slot = _asInt(pair[1], 'path.step.slot');
      if (node < 0 || slot < 0) {
        throw const FormatException('path.step is negative');
      }
      steps.add(PathStep(node, slot));
    }
    return EditorPath(steps);
  }

  static Map<String, Object?> _nodeToJson(MathNode node) => switch (node) {
    CharNode(:final char) => {'t': 'c', 'v': char},
    SymbolNode(:final kind) => {'t': 'sym', 'v': kind.name},
    FractionNode(:final whole, :final numerator, :final denominator) => {
      't': 'frac',
      if (whole != null) 'whole': rowToJson(whole),
      'num': rowToJson(numerator),
      'den': rowToJson(denominator),
    },
    SupNode(:final exponent) => {'t': 'sup', 'e': rowToJson(exponent)},
    RootNode(:final index, :final radicand) => {
      't': 'root',
      if (index != null) 'i': rowToJson(index),
      'r': rowToJson(radicand),
    },
    ParenNode(:final content) => {'t': 'paren', 'c': rowToJson(content)},
    AbsNode(:final content) => {'t': 'abs', 'c': rowToJson(content)},
    FuncNode(:final function, :final base, :final args) => {
      't': 'fn',
      'id': function.id,
      if (base != null) 'b': rowToJson(base),
      'a': [for (final a in args) rowToJson(a)],
    },
    SciExpNode(:final exponent) => {'t': 'sci', 'e': rowToJson(exponent)},
    ValueChipNode(:final value, :final sourceHistoryId) => {
      't': 'chip',
      'v': _valueToJson(value),
      's': ?sourceHistoryId,
    },
  };

  static MathNode _nodeFromJson(Object? json, int depth) {
    final map = _asMap(json, 'node');
    switch (_asString(map['t'], 'node.t')) {
      case 'c':
        final v = _asString(map['v'], 'c.v');
        if (!_isAllowedChar(v)) {
          throw FormatException('invalid character: "$v"');
        }
        return CharNode(v);
      case 'sym':
        final v = _asString(map['v'], 'sym.v');
        for (final kind in SymbolKind.values) {
          if (kind.name == v) return SymbolNode(kind);
        }
        throw FormatException('unknown symbol: "$v"');
      case 'frac':
        return FractionNode(
          whole: map.containsKey('whole')
              ? _rowFromJson(map['whole'], depth)
              : null,
          numerator: _rowFromJson(map['num'], depth),
          denominator: _rowFromJson(map['den'], depth),
        );
      case 'sup':
        return SupNode(exponent: _rowFromJson(map['e'], depth));
      case 'root':
        return RootNode(
          index: map.containsKey('i') ? _rowFromJson(map['i'], depth) : null,
          radicand: _rowFromJson(map['r'], depth),
        );
      case 'paren':
        return ParenNode(content: _rowFromJson(map['c'], depth));
      case 'abs':
        return AbsNode(content: _rowFromJson(map['c'], depth));
      case 'fn':
        final function = FunctionRef.parse(_asString(map['id'], 'fn.id'));
        final argsJson = _asList(map['a'], 'fn.a');
        final hasBase = map.containsKey('b');
        _checkFunctionShape(function, argsJson.length, hasBase);
        return FuncNode(
          function: function,
          base: hasBase ? _rowFromJson(map['b'], depth) : null,
          args: [for (final a in argsJson) _rowFromJson(a, depth)],
        );
      case 'sci':
        return SciExpNode(exponent: _rowFromJson(map['e'], depth));
      case 'chip':
        return ValueChipNode(
          value: _valueFromJson(map['v']),
          sourceHistoryId: map.containsKey('s')
              ? _asString(map['s'], 'chip.s')
              : null,
        );
      default:
        throw FormatException('unknown node tag: "${map['t']}"');
    }
  }

  /// Checks that a function node has a shape the editor can produce
  /// (as in [EditorOps.insertFunc]): a user function named `a`–`z` with
  /// one argument, `log_base` with a base and one argument, or a
  /// builtin function with as many arguments as its arity.
  static void _checkFunctionShape(
    FunctionRef function,
    int args,
    bool hasBase,
  ) {
    final id = function.id;
    final int arity;
    var needsBase = false;
    switch (function) {
      case UserFunctionRef(:final name):
        if (!isLowerChar(name)) {
          throw FormatException('invalid function name: "$id"');
        }
        arity = 1;
      case BuiltinRef():
        final builtin = Builtins.byId[id];
        if (builtin == null || builtin.kind != BuiltinKind.function) {
          throw FormatException('unknown function: "$id"');
        }
        needsBase = id == 'log_base';
        arity = needsBase ? 1 : builtin.arity;
    }
    if (args != arity || hasBase != needsBase) {
      throw FormatException('wrong arguments for function: "$id"');
    }
  }

  /// Serializes a value (variable snapshots, history).
  static Map<String, Object?> valueToJson(Value value) => _valueToJson(value);

  /// Deserializes a value (throws [FormatException]).
  static Value valueFromJson(Object? json) => _valueFromJson(json);

  static Map<String, Object?> _valueToJson(Value value) => switch (value) {
    RationalValue(:final num, :final den) => {
      'r': ['$num', '$den'],
    },
    RealValue(:final v) => {'d': v},
  };

  static Value _valueFromJson(Object? json) {
    final map = _asMap(json, 'chip.v');
    if (map.containsKey('r')) {
      final pair = _asList(map['r'], 'chip.v.r');
      if (pair.length != 2) {
        throw const FormatException('chip.v.r needs 2 numbers');
      }
      final num = BigInt.tryParse(_asString(pair[0], 'chip.v.r.num'));
      final den = BigInt.tryParse(_asString(pair[1], 'chip.v.r.den'));
      if (num == null || den == null) {
        throw const FormatException('chip.v.r is invalid');
      }
      if (den == BigInt.zero) {
        throw const FormatException('chip.v.r denominator is 0');
      }
      return RationalValue(num, den);
    }
    if (map.containsKey('d')) {
      final d = map['d'];
      if (d is! num) throw const FormatException('chip.v.d is invalid');
      final v = d.toDouble();
      if (!v.isFinite) throw const FormatException('chip.v.d is not finite');
      return RealValue(v);
    }
    throw const FormatException('chip.v without r/d');
  }

  /// Allowed characters (as in [EditorOps.insertChar]).
  static bool _isAllowedChar(String v) =>
      isDigitOrSeparatorChar(v) || isLowerChar(v) || isOperatorChar(v);

  static Map<String, Object?> _asMap(Object? json, String what) {
    if (json is! Map) throw FormatException('$what: not an object');
    final out = <String, Object?>{};
    for (final entry in json.entries) {
      if (entry.key is! String) {
        throw FormatException('$what: key is not a string');
      }
      out[entry.key as String] = entry.value;
    }
    return out;
  }

  static List<Object?> _asList(Object? json, String what) {
    if (json is! List) throw FormatException('$what: not a list');
    return json.cast<Object?>();
  }

  static String _asString(Object? json, String what) {
    if (json is! String) throw FormatException('$what: not a string');
    return json;
  }

  static int _asInt(Object? json, String what) {
    if (json is! int) throw FormatException('$what: not an integer');
    return json;
  }

  static void _checkTag(Map<String, Object?> map, String tag) {
    if (map['t'] != tag) throw FormatException('not a $tag object');
  }
}
