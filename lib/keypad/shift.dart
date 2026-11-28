import 'package:flutter_riverpod/flutter_riverpod.dart';

/// SHIFT state of the keypad (concept 6.3): armed once.
///
/// SHIFT toggles; the next key with a second function triggers it, any
/// other key its main function. After that SHIFT is off again.
final shiftProvider = NotifierProvider<ShiftNotifier, bool>(ShiftNotifier.new);

/// SHIFT modifier (as on a school calculator).
final class ShiftNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// SHIFT key: arm or release again.
  void toggle() => state = !state;

  /// Release after any other key.
  void disarm() {
    if (state) state = false;
  }
}
