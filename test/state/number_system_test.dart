import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vertex/keypad/layout_spec.dart';
import 'package:vertex/state/deck_page.dart';
import 'package:vertex/state/settings.dart';

/// The number system applies to input and display and is kept when
/// the page changes (the chip in the top bar shows it everywhere).
void main() {
  test('a page change leaves the number system in place', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final settings = c.read(settingsProvider.notifier);
    final deck = c.read(deckPageProvider.notifier);
    deck.show(DeckPage.sys.index);
    settings.setDisplayBase(16);
    for (final page in DeckPage.values) {
      deck.show(page.index);
      expect(c.read(settingsProvider).displayBase, 16, reason: page.name);
    }
    settings.setDisplayBase(10);
    expect(c.read(settingsProvider).displayBase, 10);
  });

  test('only 2, 8, 10 and 16', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(settingsProvider.notifier).setDisplayBase(12);
    expect(c.read(settingsProvider).displayBase, 10);
  });
}
