import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vertex_math/vertex_math.dart';

import '../design/region.dart';
import '../model/settings.dart';
import '../model/viewport.dart';
import 'persistence.dart';

export '../model/settings.dart';

/// Resolves the decimal separator against [locale] (concept 5.1, 10.14).
String resolveSeparator(Settings settings, Locale? locale) {
  switch (settings.separator) {
    case DecimalSeparatorPref.comma:
      return ',';
    case DecimalSeparatorPref.point:
      return '.';
    case DecimalSeparatorPref.system:
      return regionDecimalSeparator(locale);
  }
}

/// Display format from the settings and [locale].
///
/// [radix] overrides the base (e.g. announcements: always decimal,
/// because screen readers read subscript digits badly).
FormatSettings displayFormat(Settings settings, Locale? locale, {int? radix}) =>
    FormatSettings(
      mode: settings.formatMode,
      digits: settings.formatDigits,
      separator: resolveSeparator(settings, locale),
      grouping: settings.digitGrouping,
      preferFractions: settings.preferFractions,
      radix: radix ?? settings.displayBase,
    );

/// Manages the settings (concept 5.5, 11.3).
///
/// Starts with the loaded values ([initialSettingsProvider]) and is
/// saved on every change via [attachPersistence].
final class SettingsNotifier extends Notifier<Settings> {
  @override
  Settings build() => ref.watch(initialSettingsProvider);

  /// Sets the appearance.
  void setTheme(ThemePreference theme) => state = state.copyWith(theme: theme);

  /// Ends the choice of the first launch with the appearance that is
  /// set.
  void confirmAppearance() => state = state.copyWith(appearanceChosen: true);

  /// Sets the number format.
  void setFormatMode(NumberFormatMode mode) =>
      state = state.copyWith(formatMode: mode);

  /// Sets the number of digits (0…12, clamped).
  void setFormatDigits(int digits) =>
      state = state.copyWith(formatDigits: digits.clamp(0, 12));

  /// Sets the decimal separator preference.
  void setSeparator(DecimalSeparatorPref separator) =>
      state = state.copyWith(separator: separator);

  /// Sets the number system for input and display (2/8/10/16 only,
  /// anything else is ignored). It is kept when the page changes; the
  /// chip in the top bar shows it everywhere.
  void setDisplayBase(int base) {
    if (base != 2 && base != 8 && base != 10 && base != 16) return;
    state = state.copyWith(displayBase: base);
  }

  /// Toggles digit grouping.
  void setDigitGrouping(bool value) =>
      state = state.copyWith(digitGrouping: value);

  /// Toggles "Prefer fractions".
  void setPreferFractions(bool value) =>
      state = state.copyWith(preferFractions: value);

  /// Toggles the angle mode (DEG/RAD chip).
  void toggleAngleMode() => state = state.copyWith(
    angleMode: state.angleMode == AngleMode.deg ? AngleMode.rad : AngleMode.deg,
  );

  /// Sets the angle mode directly.
  void setAngleMode(AngleMode mode) => state = state.copyWith(angleMode: mode);

  /// Sets the launch behavior of the angle mode.
  void setAngleStart(AngleStartPref pref) =>
      state = state.copyWith(angleStart: pref);

  /// Toggles haptic feedback.
  void setHaptics(bool value) => state = state.copyWith(haptics: value);

  /// Toggles the graph grid (concept 8.2, "⋯" menu).
  void setShowGrid(bool value) =>
      state = state.copyWith(graph: state.graph.copyWith(showGrid: value));

  /// Toggles the axis labels (concept 8.2, "⋯" menu).
  void setShowLabels(bool value) =>
      state = state.copyWith(graph: state.graph.copyWith(showLabels: value));

  /// Remembers the graph viewport (`null` = standard, concept 8.2/11.3).
  void setLastViewport(GraphViewport? viewport) => state = state.copyWith(
    graph: state.graph.copyWith(lastViewport: () => viewport),
  );

  /// Marks the tip [tip] as seen.
  void markTipSeen(String tip) {
    if (state.seenTips.contains(tip)) return;
    state = state.copyWith(seenTips: {...state.seenTips, tip});
  }

  /// Remembers that the store was asked for its rating dialog at [time].
  void markReviewAsked(DateTime time) =>
      state = state.copyWith(reviewAskedAt: time);

  /// Resets all settings to defaults.
  void reset() => state = const Settings();
}

/// The settings that decide how a number is displayed, everything
/// else at its default.
///
/// Views that format numbers watch this instead of [settingsProvider]:
/// they do not rebuild when, for example, the graph viewport is saved.
final numberSettingsProvider = Provider<Settings>((ref) {
  final s = ref.watch(
    settingsProvider.select(
      (s) => (
        s.formatMode,
        s.formatDigits,
        s.separator,
        s.digitGrouping,
        s.preferFractions,
        s.displayBase,
      ),
    ),
  );
  return Settings(
    formatMode: s.$1,
    formatDigits: s.$2,
    separator: s.$3,
    digitGrouping: s.$4,
    preferFractions: s.$5,
    displayBase: s.$6,
  );
});

/// Current settings.
final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(
  SettingsNotifier.new,
);
