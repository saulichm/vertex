import 'package:vertex_math/vertex_math.dart';

import '../../l10n/src/app_localizations.dart';

/// Textual graph summary for screen readers (concept 10.13).
///
/// Example: "f, zeros at −1.41 and 1.41, minimum at 0, −2". Every entry
/// names the function; known POIs (currently only available for the
/// selected function) are appended as phrases. Numbers with 4
/// significant digits ([separator]).
String graphSummary(
  AppLocalizations l10n,
  List<({String name, List<Poi> pois})> entries, {
  required String separator,
}) {
  if (entries.isEmpty) return l10n.graphSumNone;
  String fmt(double v) =>
      Formatter.formatDoubleSig(v, 4).replaceAll('.', separator);
  String join(List<String> values) {
    if (values.length <= 1) return values.join();
    return '${values.sublist(0, values.length - 1).join(', ')} '
        '${l10n.graphSumAnd} ${values.last}';
  }

  String entry(({String name, List<Poi> pois}) e) {
    final phrases = <String>[];
    final zeros = [
      for (final p in e.pois)
        if (p.type == PoiType.zero) fmt(p.x),
    ];
    if (zeros.length == 1) {
      phrases.add(l10n.graphSumZeroOne(zeros.single));
    } else if (zeros.isNotEmpty) {
      phrases.add(l10n.graphSumZeros(join(zeros)));
    }
    for (final p in e.pois) {
      if (p.type == PoiType.minimum) {
        phrases.add(l10n.graphSumMin('${fmt(p.x)}, ${fmt(p.y)}'));
      } else if (p.type == PoiType.maximum) {
        phrases.add(l10n.graphSumMax('${fmt(p.x)}, ${fmt(p.y)}'));
      } else if (p.type == PoiType.yIntercept) {
        phrases.add(l10n.graphSumY(fmt(p.y)));
      }
    }
    final cuts = <String, List<String>>{};
    for (final p in e.pois) {
      if (p.type == PoiType.intersection) {
        cuts.putIfAbsent(p.other ?? '', () => []).add(fmt(p.x));
      }
    }
    for (final other in cuts.keys) {
      final values = cuts[other]!;
      if (values.length == 1) {
        phrases.add(l10n.graphSumInterOne(other, values.single));
      } else {
        phrases.add(l10n.graphSumInter(other, join(values)));
      }
    }
    if (phrases.isEmpty) return e.name;
    return '${e.name}, ${phrases.join(', ')}';
  }

  return entries.map(entry).join('; ');
}
