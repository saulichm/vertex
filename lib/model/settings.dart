import 'package:flutter/foundation.dart';
import 'package:vertex_math/vertex_math.dart';

import 'viewport.dart';

/// Theme preference (concept 11.3).
enum ThemePreference { system, light, dark }

/// Decimal separator preference (concept 11.3).
enum DecimalSeparatorPref { system, comma, point }

/// Launch behavior of the angle mode (concept 11.3).
enum AngleStartPref { last, deg, rad }

/// Graph settings (concept 11.3).
@immutable
final class GraphPrefs {
  const GraphPrefs({
    this.showGrid = true,
    this.showLabels = true,
    this.lastViewport,
  });

  final bool showGrid;
  final bool showLabels;

  /// Last used graph viewport (`null` = standard).
  final GraphViewport? lastViewport;

  GraphPrefs copyWith({
    bool? showGrid,
    bool? showLabels,
    GraphViewport? Function()? lastViewport,
  }) => GraphPrefs(
    showGrid: showGrid ?? this.showGrid,
    showLabels: showLabels ?? this.showLabels,
    lastViewport: lastViewport != null ? lastViewport() : this.lastViewport,
  );

  @override
  bool operator ==(Object other) =>
      other is GraphPrefs &&
      other.showGrid == showGrid &&
      other.showLabels == showLabels &&
      other.lastViewport == lastViewport;

  @override
  int get hashCode => Object.hash(showGrid, showLabels, lastViewport);
}

/// Settings (concept 11.3; the UI follows in M5).
@immutable
final class Settings {
  const Settings({
    this.theme = ThemePreference.system,
    this.appearanceChosen = true,
    this.formatMode = NumberFormatMode.auto,
    this.formatDigits = 6,
    this.separator = DecimalSeparatorPref.system,
    this.digitGrouping = true,
    this.preferFractions = false,
    this.displayBase = 10,
    this.angleMode = AngleMode.deg,
    this.angleStart = AngleStartPref.last,
    this.haptics = true,
    this.graph = const GraphPrefs(),
    this.seenTips = const {},
    this.reviewAskedAt,
  });

  final ThemePreference theme;

  /// `false` until the appearance has been chosen on the first launch
  /// (concept 5.5). Settings made in code are complete: only a launch
  /// without stored settings has this question open.
  final bool appearanceChosen;
  final NumberFormatMode formatMode;
  final int formatDigits;
  final DecimalSeparatorPref separator;
  final bool digitGrouping;
  final bool preferFractions;

  /// Display base of integers (2/8/10/16, auto mode only). Not stored:
  /// every launch starts in decimal (concept 6.3).
  final int displayBase;
  final AngleMode angleMode;
  final AngleStartPref angleStart;
  final bool haptics;
  final GraphPrefs graph;
  final Set<String> seenTips;

  /// When the store was last asked to show its rating dialog (`null` =
  /// never). The store decides whether the dialog really appears.
  final DateTime? reviewAskedAt;

  Settings copyWith({
    ThemePreference? theme,
    bool? appearanceChosen,
    NumberFormatMode? formatMode,
    int? formatDigits,
    DecimalSeparatorPref? separator,
    bool? digitGrouping,
    bool? preferFractions,
    int? displayBase,
    AngleMode? angleMode,
    AngleStartPref? angleStart,
    bool? haptics,
    GraphPrefs? graph,
    Set<String>? seenTips,
    DateTime? reviewAskedAt,
  }) => Settings(
    theme: theme ?? this.theme,
    appearanceChosen: appearanceChosen ?? this.appearanceChosen,
    formatMode: formatMode ?? this.formatMode,
    formatDigits: formatDigits ?? this.formatDigits,
    separator: separator ?? this.separator,
    digitGrouping: digitGrouping ?? this.digitGrouping,
    preferFractions: preferFractions ?? this.preferFractions,
    displayBase: displayBase ?? this.displayBase,
    angleMode: angleMode ?? this.angleMode,
    angleStart: angleStart ?? this.angleStart,
    haptics: haptics ?? this.haptics,
    graph: graph ?? this.graph,
    seenTips: seenTips ?? this.seenTips,
    reviewAskedAt: reviewAskedAt ?? this.reviewAskedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is Settings &&
      other.theme == theme &&
      other.appearanceChosen == appearanceChosen &&
      other.formatMode == formatMode &&
      other.formatDigits == formatDigits &&
      other.separator == separator &&
      other.digitGrouping == digitGrouping &&
      other.preferFractions == preferFractions &&
      other.displayBase == displayBase &&
      other.angleMode == angleMode &&
      other.angleStart == angleStart &&
      other.haptics == haptics &&
      other.graph == graph &&
      other.seenTips.length == seenTips.length &&
      other.seenTips.containsAll(seenTips) &&
      other.reviewAskedAt == reviewAskedAt;

  @override
  int get hashCode => Object.hash(
    theme,
    appearanceChosen,
    formatMode,
    formatDigits,
    separator,
    digitGrouping,
    preferFractions,
    displayBase,
    angleMode,
    angleStart,
    haptics,
    graph,
    Object.hashAllUnordered(seenTips),
    reviewAskedAt,
  );
}

/// One-time tips (concept 7.3).
abstract final class TipIds {
  /// "Use ▶ to leave the exponent" (after the first commit with a Sup).
  static const String supExit = 'sup-exit';
}
