import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/store_review.dart';
import 'editor_events.dart';
import 'history.dart';
import 'settings.dart';

/// When Vertex asks for a rating in the store.
///
/// Only people who have used the app for a while are asked, right after
/// a result and never twice within [pause].
abstract final class ReviewPrompt {
  /// History entries needed before the first request.
  static const int minEntries = 10;

  /// Different days these entries must come from.
  static const int minDays = 3;

  /// Time between two requests.
  static const Duration pause = Duration(days: 120);

  /// Wait after a result, so that the dialog does not cut into a
  /// series of calculations. A further result restarts the wait.
  static const Duration delay = Duration(seconds: 2);

  /// Whether a request is due at [now].
  static bool isDue(HistoryState history, Settings settings, DateTime now) {
    final asked = settings.reviewAskedAt;
    // A clock that was set back counts as "asked recently".
    if (asked != null && now.difference(asked) < pause) return false;
    if (history.entries.length < minEntries) return false;
    final days = <(int, int, int)>{};
    for (final entry in history.entries) {
      final time = entry.createdAt.toLocal();
      days.add((time.year, time.month, time.day));
    }
    return days.length >= minDays;
  }
}

/// Shows the rating dialog of the store; `null` where there is none.
/// Tests override it.
final storeReviewProvider = Provider<Future<void> Function()?>(
  (ref) => VxStoreReview.supported ? VxStoreReview.request : null,
);

/// Asks for a rating after a new history entry once [ReviewPrompt.isDue]
/// holds. The app watches this provider to keep it running.
final reviewPromptProvider = Provider<void>((ref) {
  final request = ref.watch(storeReviewProvider);
  if (request == null) return;
  Timer? timer;
  ref.onDispose(() => timer?.cancel());
  ref.listen<int>(historyProvider.select((history) => history.entries.length), (
    previous,
    next,
  ) {
    timer?.cancel();
    if (previous == null || next <= previous) return;
    final now = ref.read(clockProvider)();
    if (!ReviewPrompt.isDue(
      ref.read(historyProvider),
      ref.read(settingsProvider),
      now,
    )) {
      return;
    }
    timer = Timer(ReviewPrompt.delay, () {
      ref
          .read(settingsProvider.notifier)
          .markReviewAsked(ref.read(clockProvider)());
      unawaited(request());
    });
  });
});
