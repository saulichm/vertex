import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Action that a selected letter performs immediately.
enum LetterPickerMode { insert, store }

/// Shared state so that AC also closes the overlaid picker.
final class LetterPickerNotifier extends Notifier<LetterPickerMode?> {
  @override
  LetterPickerMode? build() => null;

  void open(LetterPickerMode mode) => state = mode;
  void close() => state = null;
}

final letterPickerProvider =
    NotifierProvider<LetterPickerNotifier, LetterPickerMode?>(
      LetterPickerNotifier.new,
    );
