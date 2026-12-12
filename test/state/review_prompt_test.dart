import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/state/editor_events.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex/state/review_prompt.dart';
import 'package:vertex/state/settings.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  final today = DateTime(2026, 12, 12, 10);

  /// A container whose clock shows [today] and that counts the requests
  /// for the rating dialog.
  (ProviderContainer, List<DateTime>) container({bool hasDialog = true}) {
    final requests = <DateTime>[];
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => today),
        storeReviewProvider.overrideWithValue(
          hasDialog ? () async => requests.add(today) : null,
        ),
      ],
    );
    addTearDown(c.dispose);
    c.read(reviewPromptProvider);
    return (c, requests);
  }

  /// Adds [count] calculations made [daysAgo] days before [today].
  void calculate(ProviderContainer c, {int count = 1, int daysAgo = 0}) {
    for (var i = 0; i < count; i++) {
      c
          .read(historyProvider.notifier)
          .addEntry(
            kind: HistoryKind.calculation,
            input: MathRow(const [CharNode('1')]),
            result: RationalValue.fromInt(1),
            angleMode: AngleMode.deg,
            now: today.subtract(Duration(days: daysAgo)),
          );
    }
  }

  group('ReviewPrompt.isDue', () {
    HistoryState history(List<int> daysAgo) {
      final (c, _) = container();
      for (final days in daysAgo) {
        calculate(c, daysAgo: days);
      }
      return c.read(historyProvider);
    }

    test('needs enough entries from enough different days', () {
      const settings = Settings();
      final regular = history([9, 9, 9, 5, 5, 5, 2, 2, 0, 0]);
      expect(ReviewPrompt.isDue(regular, settings, today), isTrue);
      final few = history([9, 5, 2, 0]);
      expect(ReviewPrompt.isDue(few, settings, today), isFalse);
      final twoDays = history([1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0]);
      expect(ReviewPrompt.isDue(twoDays, settings, today), isFalse);
    });

    test('waits between two requests', () {
      final regular = history([9, 9, 9, 5, 5, 5, 2, 2, 0, 0]);
      Settings askedDaysAgo(int days) =>
          Settings(reviewAskedAt: today.subtract(Duration(days: days)));
      expect(ReviewPrompt.isDue(regular, askedDaysAgo(30), today), isFalse);
      expect(ReviewPrompt.isDue(regular, askedDaysAgo(119), today), isFalse);
      expect(ReviewPrompt.isDue(regular, askedDaysAgo(120), today), isTrue);
      // The clock was set back after the last request.
      expect(ReviewPrompt.isDue(regular, askedDaysAgo(-5), today), isFalse);
    });
  });

  group('reviewPromptProvider', () {
    test('asks once, a moment after the result of a regular user', () {
      fakeAsync((async) {
        final (c, requests) = container();
        calculate(c, count: 5, daysAgo: 6);
        calculate(c, count: 4, daysAgo: 3);
        async.elapse(const Duration(minutes: 1));
        expect(requests, isEmpty, reason: 'nine entries on two days');

        calculate(c);
        async.elapse(ReviewPrompt.delay - const Duration(milliseconds: 1));
        expect(requests, isEmpty, reason: 'not before the wait is over');
        async.elapse(const Duration(milliseconds: 1));
        expect(requests, hasLength(1));
        expect(c.read(settingsProvider).reviewAskedAt, today);

        calculate(c, count: 3);
        async.elapse(const Duration(minutes: 1));
        expect(requests, hasLength(1), reason: 'asked a moment ago');
      });
    });

    test('a further result restarts the wait', () {
      fakeAsync((async) {
        final (c, requests) = container();
        calculate(c, count: 5, daysAgo: 6);
        calculate(c, count: 5, daysAgo: 3);
        calculate(c);
        async.elapse(const Duration(seconds: 1));
        calculate(c);
        async.elapse(const Duration(seconds: 1));
        expect(requests, isEmpty);
        async.elapse(const Duration(seconds: 1));
        expect(requests, hasLength(1));
      });
    });

    test('clearing the history asks for nothing', () {
      fakeAsync((async) {
        final (c, requests) = container();
        calculate(c, count: 5, daysAgo: 6);
        calculate(c, count: 5, daysAgo: 3);
        calculate(c);
        c.read(historyProvider.notifier).clear();
        async.elapse(const Duration(minutes: 1));
        expect(requests, isEmpty);
        expect(c.read(settingsProvider).reviewAskedAt, isNull);
      });
    });

    test('does nothing where the store has no dialog', () {
      fakeAsync((async) {
        final (c, requests) = container(hasDialog: false);
        calculate(c, count: 5, daysAgo: 6);
        calculate(c, count: 5, daysAgo: 3);
        calculate(c);
        async.elapse(const Duration(minutes: 1));
        expect(requests, isEmpty);
        expect(c.read(settingsProvider).reviewAskedAt, isNull);
      });
    });
  });
}
