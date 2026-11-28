import 'package:flutter/foundation.dart';

/// Logs a failure that was handled where it occurred, in debug builds
/// only: [where] it happened, the type of [error] and the [stack].
///
/// The text of the error is left out: it may quote what the user typed.
/// Release builds log nothing.
void logFailure(String where, Object error, StackTrace stack) {
  if (!kDebugMode) return;
  debugPrint('$where failed: ${error.runtimeType}');
  debugPrintStack(stackTrace: stack, maxFrames: 20);
}
