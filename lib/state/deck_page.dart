import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Page of the function deck that the keypads show, as the index of a
/// `DeckPage` (concept 6.3).
///
/// Belongs to the session: it is not stored, so every launch starts on
/// the first page ("Basic").
final class DeckPageNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Shows [page].
  void show(int page) {
    if (state != page) state = page;
  }
}

/// Page of the function deck (see [DeckPageNotifier]).
final deckPageProvider = NotifierProvider<DeckPageNotifier, int>(
  DeckPageNotifier.new,
);
