import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:vertex_math/vertex_math.dart';

import '../model/history.dart';
import '../model/settings.dart';
import '../model/viewport.dart';

/// JSON codecs for settings, workspace and history (concept 10.10).
///
/// What is stored are editor trees (`MathRow` JSON) and values, never
/// the AST. Decoding is lenient per field: unknown or wrongly typed
/// fields fall back to defaults, only an unusable root throws
/// [FormatException] (the caller then uses complete defaults).
///
/// An entry that cannot be decoded (a variable, a function, a history
/// entry, `ans`) is left out, and `onDropped` is called once for each:
/// the result is usable, but saving it would erase what was left out.
/// The caller keeps a copy of the document for that case (see
/// `JsonStore.keepIncomplete`).
abstract final class Codecs {
  /// Encodes [settings].
  static Map<String, Object?> settingsToJson(Settings settings) => {
    'theme': settings.theme.name,
    'appearanceChosen': settings.appearanceChosen,
    'formatMode': settings.formatMode.name,
    'formatDigits': settings.formatDigits,
    'separator': settings.separator.name,
    'grouping': settings.digitGrouping,
    'preferFractions': settings.preferFractions,
    'angleMode': settings.angleMode.name,
    'angleStart': settings.angleStart.name,
    'haptics': settings.haptics,
    'graph': {
      'grid': settings.graph.showGrid,
      'labels': settings.graph.showLabels,
      'viewport': _viewportToJson(settings.graph.lastViewport),
    },
    'seenTips': settings.seenTips.toList(),
    'reviewAskedAt': settings.reviewAskedAt?.toUtc().toIso8601String(),
  };

  /// Decodes settings (`const Settings()` for an empty root).
  static Settings settingsFromJson(Object? json) {
    final map = _asMap(json, 'settings');
    const fallback = Settings();
    return Settings(
      theme: _asEnum(ThemePreference.values, map['theme']) ?? fallback.theme,
      // Missing in a document written before the choice existed: asked
      // once.
      appearanceChosen: _asBool(map['appearanceChosen']) ?? false,
      formatMode:
          _asEnum(NumberFormatMode.values, map['formatMode']) ??
          fallback.formatMode,
      formatDigits:
          _asIntIn(map['formatDigits'], 0, 12) ?? fallback.formatDigits,
      separator:
          _asEnum(DecimalSeparatorPref.values, map['separator']) ??
          fallback.separator,
      digitGrouping: _asBool(map['grouping']) ?? fallback.digitGrouping,
      preferFractions:
          _asBool(map['preferFractions']) ?? fallback.preferFractions,
      angleMode:
          _asEnum(AngleMode.values, map['angleMode']) ?? fallback.angleMode,
      angleStart:
          _asEnum(AngleStartPref.values, map['angleStart']) ??
          fallback.angleStart,
      haptics: _asBool(map['haptics']) ?? fallback.haptics,
      graph: _graphFromJson(map['graph']),
      seenTips: _seenTipsFromJson(map['seenTips']),
      reviewAskedAt: _optionalDateFromJson(map['reviewAskedAt']),
    );
  }

  /// Encodes [workspace].
  static Map<String, Object?> workspaceToJson(Workspace workspace) => {
    'revision': workspace.revision,
    'variables': {
      for (final entry in workspace.variables.entries)
        entry.key: _variableToJson(entry.value),
    },
    'functions': {
      for (final entry in workspace.functions.entries)
        entry.key: _functionToJson(entry.value),
    },
  };

  /// Decodes a workspace (empty if the entries are unusable).
  ///
  /// [onDropped] is called for every definition that is left out.
  static Workspace workspaceFromJson(
    Object? json, {
    void Function()? onDropped,
  }) {
    final map = _asMap(json, 'workspace');
    final variables = <String, VariableDef>{};
    final functions = <String, FunctionDef>{};
    final rawVars = map['variables'];
    if (rawVars is Map) {
      for (final entry in rawVars.entries) {
        final def = _variableFromJson(entry.key, entry.value);
        if (def != null) {
          variables[def.name] = def;
        } else {
          onDropped?.call();
        }
      }
    } else if (rawVars != null) {
      onDropped?.call();
    }
    final rawFuncs = map['functions'];
    if (rawFuncs is Map) {
      for (final entry in rawFuncs.entries) {
        final def = _functionFromJson(entry.key, entry.value);
        if (def != null) {
          functions[def.name] = def;
        } else {
          onDropped?.call();
        }
      }
    } else if (rawFuncs != null) {
      onDropped?.call();
    }
    // Functions that call each other in a circle cannot be evaluated
    // and commit never stores them: damaged data, dropped like the rest.
    final cyclic = Dependencies.functionsOnCycles(
      Workspace(functions: functions),
    );
    for (final name in cyclic) {
      if (functions.remove(name) != null) onDropped?.call();
    }
    return Workspace(
      variables: variables,
      functions: functions,
      revision: _asInt(map['revision']) ?? 0,
    );
  }

  /// Encodes [state] (entries oldest first).
  static Map<String, Object?> historyToJson(HistoryState state) => {
    'ans': EditorJson.valueToJson(state.ans),
    'entries': [for (final entry in state.entries) _entryToJson(entry)],
  };

  /// JSON text per entry: entries are immutable, so an entry is only
  /// encoded once and later saves reuse its text.
  static final Expando<String> _entryText = Expando<String>('entryJson');

  /// Number of entries encoded so far (tests: saves are incremental).
  @visibleForTesting
  static int debugEntryEncodes = 0;

  /// Encodes [state] as JSON text, equal to
  /// `jsonEncode(historyToJson(state))`.
  ///
  /// The history is saved after every commit. Encoding all 1000 entries
  /// again each time cost a frame; with the per-entry cache only new or
  /// changed entries are encoded.
  static String historyToJsonText(HistoryState state) {
    final buffer = StringBuffer('{"ans":')
      ..write(jsonEncode(EditorJson.valueToJson(state.ans)))
      ..write(',"entries":[');
    var first = true;
    for (final entry in state.entries) {
      if (!first) buffer.write(',');
      first = false;
      var text = _entryText[entry];
      if (text == null) {
        text = jsonEncode(_entryToJson(entry));
        _entryText[entry] = text;
        debugEntryEncodes++;
      }
      buffer.write(text);
    }
    buffer.write(']}');
    return buffer.toString();
  }

  /// Decodes a history (truncates to 1000 entries).
  ///
  /// [onDropped] is called for every entry that is left out (damaged or
  /// beyond the limit) and for an `ans` that cannot be decoded.
  static HistoryState historyFromJson(
    Object? json, {
    void Function()? onDropped,
  }) {
    final map = _asMap(json, 'history');
    final entries = <HistoryEntry>[];
    final raw = map['entries'];
    if (raw is List) {
      for (final item in raw) {
        final entry = _entryFromJson(item);
        if (entry != null) {
          entries.add(entry);
        } else {
          onDropped?.call();
        }
      }
    } else if (raw != null) {
      onDropped?.call();
    }
    final surplus = entries.length - HistoryState.maxEntries;
    for (var i = 0; i < surplus; i++) {
      onDropped?.call();
    }
    final trimmed = surplus > 0 ? entries.sublist(surplus) : entries;
    return HistoryState(
      entries: trimmed,
      ans: _ansFromJson(map['ans'], onDropped),
    );
  }
}

/// Encodes a variable definition.
Map<String, Object?> _variableToJson(VariableDef def) => {
  'source': EditorJson.rowToJson(def.source),
  'value': EditorJson.valueToJson(def.value),
  'updatedAt': def.updatedAt.toIso8601String(),
};

/// Decodes a variable (`null` if damaged).
VariableDef? _variableFromJson(Object? key, Object? json) {
  if (key is! String || json is! Map) return null;
  try {
    return VariableDef(
      name: key,
      source: EditorJson.rowFromJson(json['source']),
      value: EditorJson.valueFromJson(json['value']),
      updatedAt: _dateFromJson(json['updatedAt']),
    );
  } on FormatException {
    return null;
  }
}

/// Encodes a function definition.
Map<String, Object?> _functionToJson(FunctionDef def) => {
  'body': EditorJson.rowToJson(def.body),
  'colorIndex': def.colorIndex,
  'visible': def.visible,
  'createdAt': def.createdAt.toIso8601String(),
  'updatedAt': def.updatedAt.toIso8601String(),
};

/// Decodes a function (`null` if damaged).
///
/// Damaged includes a reserved or malformed name and a body that does
/// not parse as an expression: such a function could never be called.
FunctionDef? _functionFromJson(Object? key, Object? json) {
  if (key is! String || json is! Map) return null;
  if (checkDefinitionName(key) != null) return null;
  try {
    final body = EditorJson.rowFromJson(json['body']);
    if (parseFunctionBody(body) == null) return null;
    return FunctionDef(
      name: key,
      body: body,
      colorIndex: _asInt(json['colorIndex']) ?? 0,
      visible: _asBool(json['visible']) ?? true,
      createdAt: _dateFromJson(json['createdAt']),
      updatedAt: _dateFromJson(json['updatedAt']),
    );
  } on FormatException {
    return null;
  }
}

/// Encodes a history entry.
Map<String, Object?> _entryToJson(HistoryEntry entry) => {
  'id': entry.id,
  'kind': entry.kind.name,
  'input': EditorJson.rowToJson(entry.input),
  if (entry.result != null) 'result': EditorJson.valueToJson(entry.result!),
  if (entry.definedName != null) 'definedName': entry.definedName,
  'angleMode': entry.angleMode.name,
  if (entry.display != null) 'display': entry.display!.name,
  'createdAt': entry.createdAt.toIso8601String(),
};

/// Decodes an entry (`null` if damaged).
HistoryEntry? _entryFromJson(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final kind = _asEnum(HistoryKind.values, json['kind']);
  if (id is! String || kind == null) return null;
  try {
    final rawResult = json['result'];
    final rawDisplay = json['display'];
    final rawName = json['definedName'];
    return HistoryEntry(
      id: id,
      kind: kind,
      input: EditorJson.rowFromJson(json['input']),
      result: rawResult == null ? null : EditorJson.valueFromJson(rawResult),
      definedName: rawName is String ? rawName : null,
      angleMode: _asEnum(AngleMode.values, json['angleMode']) ?? AngleMode.deg,
      display: rawDisplay == null
          ? null
          : _asEnum(DisplayOverride.values, rawDisplay),
      createdAt: _dateFromJson(json['createdAt']),
    );
  } on FormatException {
    return null;
  }
}

/// Decodes `ans` (0 if missing; 0 and [onDropped] if damaged).
Value _ansFromJson(Object? json, void Function()? onDropped) {
  if (json == null) return RationalValue.fromInt(0);
  try {
    return EditorJson.valueFromJson(json);
  } on FormatException {
    onDropped?.call();
    return RationalValue.fromInt(0);
  }
}

/// Decodes graph settings (defaults if damaged).
GraphPrefs _graphFromJson(Object? json) {
  if (json is! Map) return const GraphPrefs();
  return GraphPrefs(
    showGrid: _asBool(json['grid']) ?? true,
    showLabels: _asBool(json['labels']) ?? true,
    lastViewport: _viewportFromJson(json['viewport']),
  );
}

/// Encodes the graph viewport (`null` → `null`).
Map<String, Object?>? _viewportToJson(GraphViewport? viewport) {
  if (viewport == null) return null;
  return {
    'cx': viewport.centerX,
    'cy': viewport.centerY,
    'ux': viewport.unitsPerPxX,
    'uy': viewport.unitsPerPxY,
  };
}

/// Decodes the graph viewport (`null` if damaged).
GraphViewport? _viewportFromJson(Object? json) {
  if (json is! Map) return null;
  final cx = _asFiniteDouble(json['cx']);
  final cy = _asFiniteDouble(json['cy']);
  final ux = _asFiniteDouble(json['ux']);
  final uy = _asFiniteDouble(json['uy']);
  if (cx == null || cy == null || ux == null || uy == null) return null;
  if (ux < 1e-12 || ux > 1e12 || uy < 1e-12 || uy > 1e12) return null;
  return GraphViewport(
    centerX: cx,
    centerY: cy,
    unitsPerPxX: ux,
    unitsPerPxY: uy,
  );
}

/// Finite number (`null` otherwise; an int is accepted).
double? _asFiniteDouble(Object? json) {
  final v = json is int ? json.toDouble() : (json is double ? json : null);
  return v != null && v.isFinite ? v : null;
}

/// Decodes seen tips (empty set if damaged).
Set<String> _seenTipsFromJson(Object? json) {
  if (json is! List) return const {};
  return {
    for (final tip in json)
      if (tip is String) tip,
  };
}

/// Decodes a point in time (now if damaged).
/// A stored point in time, `null` if missing or unreadable.
DateTime? _optionalDateFromJson(Object? json) =>
    json is String ? DateTime.tryParse(json) : null;

DateTime _dateFromJson(Object? json) =>
    json is String ? DateTime.tryParse(json) ?? DateTime.now() : DateTime.now();

/// The root must be an object.
Map<String, Object?> _asMap(Object? json, String what) {
  if (json is! Map<String, Object?>) {
    throw FormatException('$what: not an object');
  }
  return json;
}

/// Enum by name (`null` if unknown).
T? _asEnum<T extends Enum>(List<T> values, Object? json) {
  if (json is! String) return null;
  for (final value in values) {
    if (value.name == json) return value;
  }
  return null;
}

/// Integer (`null` if unusable).
int? _asInt(Object? json) => json is int ? json : null;

/// Integer in [min]…[max] (`null` otherwise).
int? _asIntIn(Object? json, int min, int max) {
  if (json is! int || json < min || json > max) return null;
  return json;
}

/// Boolean (`null` if unusable).
bool? _asBool(Object? json) => json is bool ? json : null;
