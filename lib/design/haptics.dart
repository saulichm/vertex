import 'package:flutter/services.dart';
import 'package:haptic_feedback/haptic_feedback.dart';

/// Semantic haptic events (concept 9.10).
enum VxHaptic {
  /// Key pressed, zoom limit, DEG/RAD switch, snackbar undo.
  light,

  /// Commit succeeded, long-press menu.
  medium,

  /// Cursor step, deck grid, trace snap.
  selection,

  /// Success (reserved).
  success,

  /// Input rejected.
  warning,

  /// Commit error.
  error,
}

/// Haptics facade: semantic types via `haptic_feedback`, falling back
/// to [HapticFeedback] from `services`.
///
/// [enabled] is fed from the settings (M5); when it is off, all haptics
/// are disabled globally.
abstract final class VxHaptics {
  /// Global switch (setting "Haptic feedback").
  static bool enabled = true;

  /// Triggers [type]. Errors are swallowed silently: haptics are never
  /// the only feedback.
  static Future<void> play(VxHaptic type) async {
    if (!enabled) return;
    try {
      await Haptics.vibrate(_toHapticsType(type));
    } on Exception {
      await _fallback(type);
    } on Error {
      await _fallback(type);
    }
  }

  static HapticsType _toHapticsType(VxHaptic type) => switch (type) {
    VxHaptic.light => HapticsType.light,
    VxHaptic.medium => HapticsType.medium,
    VxHaptic.selection => HapticsType.selection,
    VxHaptic.success => HapticsType.success,
    VxHaptic.warning => HapticsType.warning,
    VxHaptic.error => HapticsType.error,
  };

  static Future<void> _fallback(VxHaptic type) async {
    try {
      switch (type) {
        case VxHaptic.light:
        case VxHaptic.selection:
          await HapticFeedback.lightImpact();
        case VxHaptic.medium:
        case VxHaptic.success:
          await HapticFeedback.mediumImpact();
        case VxHaptic.warning:
          await HapticFeedback.lightImpact();
        case VxHaptic.error:
          await HapticFeedback.heavyImpact();
      }
    } on Exception {
      // No haptic feedback available, carry on silently.
    } on Error {
      // No haptic feedback available, carry on silently.
    }
  }
}
