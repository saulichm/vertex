// Starts the app through its real `main()`: platform directory lookup,
// loading and saving the documents, license registration. Run it on a
// device or simulator:
//
//   flutter test integration_test/persistence_test.dart -d <device>
//
// The test adds one calculation to the history of the installed app.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vertex/main.dart' as app;
import 'package:vertex/state/history.dart';
import 'package:vertex_math/vertex_math.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final appearanceContinue = find.byKey(const ValueKey('appearance:continue'));

  /// Waits in real time. No settle: the caret blinks permanently.
  Future<void> wait(WidgetTester tester, [int milliseconds = 600]) async {
    final end = DateTime.now().add(Duration(milliseconds: milliseconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// A first launch asks for the appearance before the app opens.
  Future<void> passAppearanceChoice(WidgetTester tester) async {
    if (appearanceContinue.evaluate().isEmpty) return;
    await tester.tap(find.text('System default'));
    await wait(tester, 150);
    await tester.tap(appearanceContinue);
    await wait(tester);
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  testWidgets('main() starts the app and a calculation survives a restart', (
    tester,
  ) async {
    await app.main();
    await wait(tester);
    await passAppearanceChoice(tester);
    final first = containerOf(tester);
    final before = first.read(historyProvider).entries.length;
    // A full history drops its oldest entry instead of growing.
    final after = before < HistoryNotifier.maxEntries ? before + 1 : before;

    // Real taps: 12 + 3 = 15.
    for (final id in ['d1', 'd2', 'plus', 'd3', 'equals']) {
      await tester.tap(find.byKey(ValueKey('key:$id')));
      await wait(tester, 150);
    }
    final committed = first.read(historyProvider).entries;
    expect(committed.length, after);
    expect(committed.last.result, RationalValue.fromInt(15));

    // Saving is debounced; afterwards the document is on disk.
    await wait(tester, 1500);
    final directory = await getApplicationSupportDirectory();
    final file = File('${directory.path}/history.json');
    expect(file.existsSync(), isTrue, reason: file.path);
    expect(jsonDecode(file.readAsStringSync()), isA<Map<String, Object?>>());

    // A second start loads everything again from the files.
    await app.main();
    await wait(tester);
    // The chosen appearance is stored: no second question.
    expect(appearanceContinue, findsNothing);
    final second = containerOf(tester);
    expect(identical(second, first), isFalse);
    final restored = second.read(historyProvider).entries;
    expect(restored.length, after);
    expect(restored.last.result, RationalValue.fromInt(15));

    // The font license registered by main() is part of the license list.
    final licenses = await LicenseRegistry.licenses.toList();
    expect(licenses.any((entry) => entry.packages.contains('Inter')), isTrue);
  });
}
