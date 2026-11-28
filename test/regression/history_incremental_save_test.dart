import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/data/codecs.dart';
import 'package:vertex/data/json_store.dart';
import 'package:vertex/data/repositories.dart';
import 'package:vertex/state/history.dart';
import 'package:vertex_math/vertex_math.dart';

/// Saving the history only encodes entries that are new or changed.
void main() {
  HistoryEntry entry(int i) => HistoryEntry(
    id: '$i',
    kind: HistoryKind.calculation,
    input: MathRow([
      FractionNode(
        numerator: MathRow([CharNode('${i % 10}')]),
        denominator: MathRow(const [CharNode('7')]),
      ),
    ]),
    result: RationalValue(BigInt.from(i), BigInt.from(7)),
    angleMode: AngleMode.deg,
    createdAt: DateTime.utc(2026, 1, 1).add(Duration(minutes: i)),
  );

  test('the text equals the map encoding', () {
    final state = HistoryState(
      entries: [for (var i = 0; i < 20; i++) entry(i)],
      ans: RationalValue.fromInt(3),
    );
    expect(
      Codecs.historyToJsonText(state),
      jsonEncode(Codecs.historyToJson(state)),
    );
    expect(
      Codecs.historyToJsonText(HistoryState()),
      '{"ans":{"r":["0","1"]},"entries":[]}',
    );
  });

  test('a new entry encodes one entry, a toggle encodes one entry', () {
    final entries = [for (var i = 0; i < 1000; i++) entry(i)];
    Codecs.historyToJsonText(HistoryState(entries: entries));
    final before = Codecs.debugEntryEncodes;
    final added = [...entries.skip(1), entry(1000)];
    Codecs.historyToJsonText(HistoryState(entries: added));
    expect(Codecs.debugEntryEncodes - before, 1);
    added[5] = added[5].copyWith(display: DisplayOverride.decimal);
    final text = Codecs.historyToJsonText(HistoryState(entries: added));
    expect(Codecs.debugEntryEncodes - before, 2);
    expect(
      Codecs.historyFromJson(jsonDecode(text)).entries[5].display,
      DisplayOverride.decimal,
    );
  });

  test('the repository writes a loadable document', () async {
    final backend = MemoryStoreBackend();
    final store = JsonStore(backend);
    final state = HistoryState(entries: [entry(1), entry(2)]);
    JsonRepositories.history(store).save(state);
    // Pending text wins on load.
    expect(await JsonRepositories.history(store).load(), state);
    await store.flush();
    expect(jsonDecode(backend.documents['history']!), {
      'schemaVersion': 1,
      'data': Codecs.historyToJson(state),
    });
    expect(await JsonRepositories.history(JsonStore(backend)).load(), state);
  });
}
